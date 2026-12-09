"""Investor ↔ startup compatibility ranking.

Weighted, explainable structured matching (configurable weights):
  industry 30% · stage 25% · investment amount 20% · thesis 15% · geography 10%

Thesis alignment uses TF-IDF cosine similarity between the investor thesis and the
startup's own description (a lightweight semantic signal, no external API).
Compatibility reflects stated preferences only — it never guarantees investor interest.
"""

from __future__ import annotations

from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics.pairwise import cosine_similarity

from app.schemas.models import Compatibility, InvestorPrefs, Pair, StartupFeatures
from app.services.assessment_engine import STAGE_ORDER, load_rubric

WEIGHTS = {"industry": 0.30, "stage": 0.25, "amount": 0.20, "thesis": 0.15, "geography": 0.10}
NEUTRAL = 0.5  # used when a preference is unspecified (neither rewarded nor penalised)

INDUSTRY_NAMES = {
    "ai": "AI", "saas": "SaaS", "fintech": "FinTech", "healthtech": "HealthTech", "edtech": "EdTech", "agritech": "AgriTech",
    "climate": "Climate", "ecommerce": "E-commerce", "logistics": "Logistics", "mobility": "Mobility", "consumer": "Consumer",
    "deeptech": "DeepTech", "gaming": "Gaming", "proptech": "PropTech", "cybersecurity": "Cybersecurity", "biotech": "BioTech",
}
STAGE_NAMES = {"IDEA": "Idea", "PRE_SEED": "Pre-seed", "SEED": "Seed", "SERIES_A": "Series A", "SERIES_B_PLUS": "Series B+"}


def _fx(currency: str) -> float | None:
    return load_rubric()["approximateFxToInr"].get((currency or "INR").upper())


def _fmt_inr(v: float) -> str:
    if v >= 1e7:
        return f"₹{v / 1e7:.1f}Cr".replace(".0Cr", "Cr")
    if v >= 1e5:
        return f"₹{v / 1e5:.0f}L"
    return f"₹{v:,.0f}"


def industry_score(inv: InvestorPrefs, st: StartupFeatures) -> tuple[float, list[str]]:
    if not inv.industries or not st.industries:
        return NEUTRAL, []
    matched = [i for i in st.industries if i in inv.industries]
    if not matched:
        return 0.0, []
    return min(1.0, 0.75 + 0.25 * len(matched) / len(st.industries)), matched


def stage_score(inv: InvestorPrefs, st: StartupFeatures) -> tuple[float, list[str]]:
    if not inv.stages or not st.stage:
        return NEUTRAL, []
    if st.stage in inv.stages:
        return 1.0, [st.stage]
    idx = STAGE_ORDER.index(st.stage) if st.stage in STAGE_ORDER else -1
    adjacent = any(abs(STAGE_ORDER.index(s) - idx) == 1 for s in inv.stages if s in STAGE_ORDER)
    return (0.4 if adjacent else 0.0), []


def amount_score(inv: InvestorPrefs, st: StartupFeatures) -> float:
    """Investor tickets are compared with the round size: a ticket covering 10–100% of the raise fits."""
    if st.fundingRequired is None or (inv.minInvestment is None and inv.maxInvestment is None):
        return NEUTRAL
    fs, fi = _fx(st.currency), _fx(inv.currency)
    if not fs or not fi:
        return NEUTRAL
    ask = st.fundingRequired * fs
    lo = (inv.minInvestment or 0) * fi
    hi = (inv.maxInvestment or float("inf")) * fi
    if ask <= 0:
        return NEUTRAL
    if lo <= ask and hi >= 0.1 * ask:
        return 1.0
    if lo > ask:  # investor's minimum ticket exceeds the whole round
        return max(0.0, ask / lo)
    return max(0.0, hi / (0.1 * ask))  # investor's maximum ticket is tiny relative to the round


def thesis_scores(pairs: list[Pair]) -> list[float]:
    texts_a, texts_b, idx = [], [], []
    for i, p in enumerate(pairs):
        if p.investor.thesis and p.startup.text:
            idx.append(i)
            texts_a.append(p.investor.thesis)
            texts_b.append(p.startup.text)
    out = [NEUTRAL] * len(pairs)
    if not idx:
        return out
    vec = TfidfVectorizer(stop_words="english", ngram_range=(1, 2), sublinear_tf=True)
    try:
        vec.fit(texts_a + texts_b)
    except ValueError:  # empty vocabulary
        return out
    A, B = vec.transform(texts_a), vec.transform(texts_b)
    for j, i in enumerate(idx):
        sim = float(cosine_similarity(A[j], B[j])[0, 0])
        out[i] = round(min(1.0, sim / 0.25), 3)  # cosine ≥ 0.25 between short texts is a strong overlap
    return out


def geography_score(inv: InvestorPrefs, st: StartupFeatures) -> tuple[float, str | None]:
    if not inv.geographies or not st.location:
        return NEUTRAL, None
    loc = st.location.lower()
    for g in inv.geographies:
        gl = g.lower().strip()
        if gl in ("global", "worldwide", "any") or gl in loc or loc in gl:
            return 1.0, g
    return 0.0, None


def score_pairs(pairs: list[Pair], weights: dict[str, float] | None = None) -> list[Compatibility]:
    w = weights or WEIGHTS
    thesis = thesis_scores(pairs)
    results = []
    for p, th in zip(pairs, thesis):
        inv, st = p.investor, p.startup
        ind, matched_ind = industry_score(inv, st)
        stg, matched_stg = stage_score(inv, st)
        amt = amount_score(inv, st)
        geo, geo_name = geography_score(inv, st)
        breakdown = {"industry": round(ind, 3), "stage": round(stg, 3), "amount": round(amt, 3), "thesis": round(th, 3), "geography": round(geo, 3)}
        total = sum(breakdown[k] * w[k] for k in w)
        # Eligibility filter: clear sector AND stage mismatch, or a hard ticket-size mismatch.
        eligible = not (ind == 0.0 and stg == 0.0) and amt >= 0.2

        reasons: list[str] = []
        if matched_ind:
            reasons.append("Invests in " + ", ".join(INDUSTRY_NAMES.get(i, i) for i in matched_ind))
        if matched_stg:
            reasons.append(f"Actively backs {STAGE_NAMES.get(matched_stg[0], matched_stg[0])}-stage companies")
        if amt == 1.0 and st.fundingRequired and (inv.minInvestment is not None or inv.maxInvestment is not None):
            fi = _fx(inv.currency) or 1
            rng = f"{_fmt_inr((inv.minInvestment or 0) * fi)}–{_fmt_inr(inv.maxInvestment * fi) if inv.maxInvestment else 'open'}"
            reasons.append(f"Ticket size {rng} fits a {_fmt_inr(st.fundingRequired * (_fx(st.currency) or 1))} raise")
        if th >= 0.6:
            reasons.append("Investment thesis closely aligns with the startup's focus")
        elif th >= 0.35:
            reasons.append("Investment thesis partially aligns with the startup's focus")
        if geo == 1.0 and geo_name:
            reasons.append(f"Invests in {geo_name}")
        if not reasons:
            reasons.append("Limited overlap with stated preferences")

        results.append(
            Compatibility(
                investorId=inv.id,
                startupId=st.id,
                score=int(round(total * 100)),
                eligible=eligible,
                breakdown=breakdown,
                reasons=reasons,
                matchedIndustries=matched_ind,
                matchedStages=matched_stg,
            )
        )
    return results
