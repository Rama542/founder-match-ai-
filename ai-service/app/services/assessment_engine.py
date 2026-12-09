"""Transparent, stage-aware rubric engine for startup assessments.

Every sub-score is a deterministic function of the submitted fields, so the same input
always yields the same output (reproducible) and every point can be explained.

Important: the rubric is a set of product heuristics. It measures how complete and
well-evidenced a startup's information is against explicit criteria. It does NOT predict
whether a startup will succeed and is not investment advice.
"""

from __future__ import annotations

import json
import math
import re
from dataclasses import dataclass, field
from datetime import datetime, timezone
from functools import lru_cache
from pathlib import Path

from app.schemas.models import AssessmentRequest, AssessmentResult, CategoryResult, Evidence

ENGINE_NAME = "foundermatch-rubric-engine"
STAGE_ORDER = ["IDEA", "PRE_SEED", "SEED", "SERIES_A", "SERIES_B_PLUS"]
PRODUCT_ORDER = ["CONCEPT", "PROTOTYPE", "MVP", "LAUNCHED", "SCALING"]


@lru_cache
def load_rubric(path: str | None = None) -> dict:
    p = Path(path) if path else Path(__file__).parent.parent / "rubric.json"
    rubric = json.loads(p.read_text(encoding="utf-8"))
    total = sum(c["maxScore"] for c in rubric["categories"])
    if total != 100:
        raise ValueError(f"Rubric category maxScores must sum to 100 (got {total})")
    return rubric


# ───────────────────────── text heuristics ─────────────────────────

_NUM = re.compile(r"\d")
_MONEY_OR_SIZE = re.compile(r"(₹|\$|€|£|\b(crore|cr|lakh|million|billion|mn|bn|tam|sam|som|cagr)\b|%)", re.I)
_PRICING = re.compile(r"\b(subscription|saas|per (month|year|user|seat|order|transaction)|commission|take rate|license|licence|freemium|pricing|margin|fee|ads?|advertising|marketplace)\b", re.I)


def _text(v: str | None) -> str:
    return (v or "").strip()


def text_quality(v: str | None, full_at: int = 280) -> float:
    """0..1 based on substance (length) and specificity (numbers / concrete terms).

    This is a heuristic proxy for clarity — labelled AI_INTERPRETATION in evidence.
    """
    t = _text(v)
    if len(t) < 20:
        return 0.0
    length = min(1.0, len(t) / full_at)
    specific = 0.15 if _NUM.search(t) else 0.0
    words = len(t.split())
    variety = min(0.15, len(set(w.lower() for w in t.split())) / max(words, 1) * 0.2)
    return round(min(1.0, 0.7 * length + specific + variety), 3)


def _ratio_log(actual: float | None, benchmark: float) -> float | None:
    """Log-scaled achievement vs. a stage benchmark: 1.0 at/above benchmark."""
    if actual is None:
        return None
    if benchmark <= 0:
        return 1.0 if actual > 0 else 0.6
    if actual <= 0:
        return 0.0
    return max(0.0, min(1.0, math.log10(actual + 1) / math.log10(benchmark + 1)))


@dataclass
class Cat:
    key: str
    label: str
    max_score: int
    parts: list[tuple[float, float]] = field(default_factory=list)  # (earned_ratio, weight)
    evidence: list[Evidence] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)

    def add(self, ratio: float, weight: float, ev: Evidence, note: str | None = None):
        self.parts.append((max(0.0, min(1.0, ratio)), weight))
        self.evidence.append(ev)
        if note:
            self.notes.append(note)

    @property
    def ratio(self) -> float:
        w = sum(p[1] for p in self.parts)
        return sum(r * wt for r, wt in self.parts) / w if w else 0.0

    @property
    def score(self) -> float:
        return round(self.ratio * self.max_score, 2)


def _src(present: bool, verified: bool = False) -> str:
    if not present:
        return "MISSING"
    return "VERIFIED" if verified else "FOUNDER_REPORTED"


# ───────────────────────── engine ─────────────────────────


def assess(req: AssessmentRequest, rubric: dict | None = None) -> AssessmentResult:
    rubric = rubric or load_rubric()
    s, m, f, v = req.startup, req.metrics, req.founder, req.verification
    cats = {c["key"]: Cat(c["key"], c["label"], c["maxScore"]) for c in rubric["categories"]}
    stage = s.stage or "IDEA"
    bench = rubric["stageBenchmarks"][stage]
    fx = rubric["approximateFxToInr"].get(s.currency.upper())
    stage_idx = STAGE_ORDER.index(stage)
    pre_revenue_stage = stage in ("IDEA", "PRE_SEED")
    mv = bool(m and m.verified) or v.metricsVerified
    missing: list[str] = []
    risks: list[str] = []
    expected_fields = 0
    present_fields = 0

    def track(name: str, present: bool, expected: bool = True):
        nonlocal expected_fields, present_fields
        if expected:
            expected_fields += 1
            if present:
                present_fields += 1
            else:
                missing.append(name)

    # 1 ── Problem & solution clarity
    c = cats["problem_solution"]
    for fname, label, val, w in (
        ("problem", "Problem statement", s.problem, 0.4),
        ("solution", "Proposed solution", s.solution, 0.4),
        ("targetCustomers", "Target customers", s.targetCustomers, 0.2),
    ):
        q = text_quality(val)
        track(label, q > 0)
        c.add(q, w, Evidence(field=fname, source="AI_INTERPRETATION" if q else "MISSING", note=f"{label}: clarity heuristic {q:.2f}" if q else f"{label} not provided"))

    # 2 ── Market opportunity
    c = cats["market"]
    tm = _text(s.targetMarket)
    q = text_quality(tm, 320)
    track("Target market description", q > 0)
    c.add(q, 0.45, Evidence(field="targetMarket", source="AI_INTERPRETATION" if q else "MISSING", note=f"Market description clarity {q:.2f}" if q else "Target market not described"))
    quantified = bool(_MONEY_OR_SIZE.search(tm)) and bool(_NUM.search(tm))
    track("Quantified market size (TAM/SAM or similar)", quantified)
    c.add(1.0 if quantified else 0.0, 0.3, Evidence(field="targetMarket", source="FOUNDER_REPORTED" if quantified else "MISSING", note="Market size is quantified" if quantified else "No quantified market size found"))
    track("Industry", bool(s.industries))
    c.add(1.0 if s.industries else 0.0, 0.1, Evidence(field="industries", source=_src(bool(s.industries)), note=", ".join(s.industries) or "No industry selected"))
    q2 = text_quality(s.targetCustomers, 160)
    c.add(q2, 0.15, Evidence(field="targetCustomers", source="AI_INTERPRETATION" if q2 else "MISSING", note="Customer segment defined" if q2 else "Customer segment not defined"))

    # 3 ── Traction & validation (relative to stage)
    c = cats["traction"]
    ps = s.productStatus
    track("Product development status", ps is not None)
    if ps:
        exp_idx = PRODUCT_ORDER.index(bench["productStatus"])
        act_idx = PRODUCT_ORDER.index(ps)
        r = 1.0 if act_idx >= exp_idx else max(0.0, 1 - 0.35 * (exp_idx - act_idx))
        c.add(r, 0.35 if pre_revenue_stage else 0.2, Evidence(field="productStatus", source="FOUNDER_REPORTED", note=f"Product status {ps} vs typical {bench['productStatus']} at {stage}"))
        if act_idx + 1 < exp_idx:
            risks.append(f"Product maturity ({ps.title()}) is behind what is typical for {stage.replace('_', ' ').title()} companies.")
    else:
        c.add(0.0, 0.35 if pre_revenue_stage else 0.2, Evidence(field="productStatus", source="MISSING", note="Product status not provided"))

    customers = m.activeCustomers if m else None
    track("Active customers", customers is not None, expected=not stage == "IDEA")
    cr = _ratio_log(customers, bench["customers"])
    if cr is None:
        # Idea-stage companies are not penalised for lacking customers: neutral credit.
        cr_val, note = (0.5, "No customers expected yet at idea stage") if stage == "IDEA" else (0.0, "Active customers not reported")
    else:
        cr_val, note = cr, f"{customers:,} active customers vs stage benchmark {bench['customers']:,}"
    c.add(cr_val, 0.3, Evidence(field="activeCustomers", source=_src(customers is not None, mv), note=note))

    mrr = m.mrr if m else None
    mrr_inr = mrr * fx if (mrr is not None and fx) else None
    if pre_revenue_stage:
        # Revenue is optional before seed: only rewarded if present, never penalised if absent.
        if mrr_inr and mrr_inr > 0:
            c.add(1.0, 0.15, Evidence(field="mrr", source=_src(True, mv), note="Early revenue reported (bonus signal for this stage)"))
    else:
        track("Monthly recurring revenue", mrr is not None)
        rr = _ratio_log(mrr_inr, bench["mrrInr"])
        c.add(rr or 0.0, 0.35, Evidence(field="mrr", source=_src(mrr is not None, mv), note=f"MRR ≈ ₹{mrr_inr:,.0f} vs stage benchmark ₹{bench['mrrInr']:,}" if mrr_inr is not None else ("MRR reported in an unsupported currency" if mrr is not None else "MRR not reported")))
        if customers is not None and customers < bench["customers"] * 0.1:
            risks.append(f"Customer base is small relative to typical {stage.replace('_', ' ').title()} companies.")

    growth = None
    if m:
        growth = m.revenueGrowthPct if m.revenueGrowthPct is not None else m.customerGrowthPct
    track("Growth rate (revenue or customers)", growth is not None, expected=stage != "IDEA")
    if growth is not None:
        g = max(0.0, min(1.0, growth / 20.0))  # 20%+ month-over-month earns full credit
        c.add(g, 0.2, Evidence(field="growth", source=_src(True, mv), note=f"Reported growth {growth:.1f}% (MoM assumed)"))
        if growth < 0:
            risks.append("Reported growth is negative.")
    elif stage != "IDEA":
        c.add(0.0, 0.2, Evidence(field="growth", source="MISSING", note="Growth not reported"))

    # 4 ── Business model
    c = cats["business_model"]
    for fname, label, val, w in (("businessModel", "Business model", s.businessModel, 0.4), ("revenueModel", "Revenue model", s.revenueModel, 0.35)):
        q = text_quality(val, 200)
        track(label, q > 0)
        c.add(q, w, Evidence(field=fname, source="AI_INTERPRETATION" if q else "MISSING", note=f"{label} clarity {q:.2f}" if q else f"{label} not described"))
    pricing = bool(_PRICING.search(f"{_text(s.businessModel)} {_text(s.revenueModel)}"))
    c.add(1.0 if pricing else 0.0, 0.15, Evidence(field="revenueModel", source="AI_INTERPRETATION", note="Monetisation mechanism identified" if pricing else "No clear monetisation mechanism identified"))
    if not pre_revenue_stage:
        has_rev = bool(mrr and mrr > 0)
        c.add(1.0 if has_rev else 0.0, 0.1, Evidence(field="mrr", source=_src(has_rev, mv), note="Model validated by revenue" if has_rev else "No revenue yet to validate the model"))

    # 5 ── Differentiation
    c = cats["differentiation"]
    q = text_quality(s.usp, 200)
    track("Unique selling proposition", q > 0)
    c.add(q, 0.5, Evidence(field="usp", source="AI_INTERPRETATION" if q else "MISSING", note=f"USP clarity {q:.2f}" if q else "USP not provided"))
    comp = _text(s.competitors)
    named = len([x for x in re.split(r"[,;\n]", comp) if len(x.strip()) > 1]) if comp else 0
    track("Competitors", named > 0)
    c.add(min(1.0, named / 3), 0.4, Evidence(field="competitors", source=_src(named > 0), note=f"{named} competitor(s) identified" if named else "No competitors listed"))
    if named == 0:
        risks.append("No competitors identified — investors usually expect a clear view of alternatives.")
    demo = bool(s.website or s.demoVideoUrl or s.productImageCount)
    c.add(1.0 if demo else 0.0, 0.1, Evidence(field="website", source=_src(demo), note="Product is publicly demonstrable" if demo else "No website, demo or product imagery"))

    # 6 ── Team & execution readiness
    c = cats["team"]
    exp_q = text_quality(f.experience, 240)
    track("Founder experience", exp_q > 0)
    c.add(exp_q, 0.35, Evidence(field="experience", source="AI_INTERPRETATION" if exp_q else "MISSING", note="Founder experience described" if exp_q else "Founder experience not provided"))
    track("Team size", s.teamSize is not None)
    if s.teamSize is not None:
        tr = min(1.0, s.teamSize / max(1, bench["teamSize"]))
        c.add(tr, 0.25, Evidence(field="teamSize", source="FOUNDER_REPORTED", note=f"Team of {s.teamSize} vs typical {bench['teamSize']} at {stage}"))
        if stage_idx >= 2 and s.teamSize < 2:
            risks.append("Single-person team at a stage where investors typically expect a founding team.")
    else:
        c.add(0.0, 0.25, Evidence(field="teamSize", source="MISSING", note="Team size not provided"))
    edu_skill = (0.5 if _text(f.education) else 0.0) + (0.5 if len(f.skills) >= 3 else 0.25 * len(f.skills) / 3 * 2)
    c.add(min(1.0, edu_skill), 0.2, Evidence(field="education", source=_src(bool(_text(f.education) or f.skills)), note="Education and skills listed" if edu_skill else "Education/skills not listed"))
    presence = (0.5 if f.linkedinUrl else 0.0) + (0.5 if _text(s.founderIntro) else 0.0)
    c.add(presence, 0.2, Evidence(field="linkedinUrl", source=_src(presence > 0), note="Professional presence / founder introduction provided" if presence else "No LinkedIn or founder introduction"))

    # 7 ── Financial sustainability
    c = cats["financial"]
    runway = m.runwayMonths if m else None
    track("Financial runway", runway is not None)
    if runway is not None:
        rr = 1.0 if runway >= 18 else 0.8 if runway >= 12 else 0.5 if runway >= 6 else 0.2
        c.add(rr, 0.4, Evidence(field="runwayMonths", source=_src(True, mv), note=f"{runway} months of runway"))
        if runway < 6:
            risks.append(f"Short runway ({runway} months) increases financing risk.")
    else:
        c.add(0.0 if not pre_revenue_stage else 0.3, 0.4, Evidence(field="runwayMonths", source="MISSING", note="Runway not reported"))
    expenses = m.monthlyExpenses if m else None
    track("Monthly operating expenses", expenses is not None, expected=stage != "IDEA")
    if expenses is not None and expenses > 0:
        burn_cover = (mrr or 0) / expenses
        br = min(1.0, 0.3 + burn_cover * 0.7) if not pre_revenue_stage else min(1.0, 0.6 + burn_cover * 0.4)
        c.add(br, 0.3, Evidence(field="monthlyExpenses", source=_src(True, mv), note=f"Revenue covers {burn_cover * 100:.0f}% of monthly expenses"))
    elif expenses == 0:
        c.add(1.0, 0.3, Evidence(field="monthlyExpenses", source=_src(True, mv), note="No reported operating expenses"))
    else:
        c.add(0.0 if stage != "IDEA" else 0.4, 0.3, Evidence(field="monthlyExpenses", source="MISSING", note="Operating expenses not reported"))
    track("Funding requirement", s.fundingRequired is not None)
    c.add(1.0 if s.fundingRequired else 0.0, 0.2, Evidence(field="fundingRequired", source=_src(s.fundingRequired is not None), note="Funding ask stated" if s.fundingRequired else "Funding ask not stated"))
    c.add(1.0 if s.fundingRaised is not None else 0.0, 0.1, Evidence(field="fundingRaised", source=_src(s.fundingRaised is not None), note="Funding history disclosed" if s.fundingRaised is not None else "Funding history not disclosed"))

    # Supporting material
    track("Pitch deck", s.hasPitchDeck)
    track("Startup description", bool(_text(s.description) or _text(s.tagline)))

    # ── Aggregate ──
    completeness = round(100 * present_fields / expected_fields, 1) if expected_fields else 0.0
    essential_missing = [n for n, ok in (("problem statement", text_quality(s.problem) > 0), ("proposed solution", text_quality(s.solution) > 0), ("funding stage", s.stage is not None), ("startup description", bool(_text(s.description) or _text(s.tagline)))) if not ok]
    insufficient = bool(essential_missing) or completeness < rubric["minimumEvidenceCompleteness"]

    any_verified = mv or v.startupVerified
    if completeness >= 80 and any_verified:
        confidence = "HIGH"
    elif completeness >= 60:
        confidence = "MEDIUM"
    else:
        confidence = "LOW"

    categories = [
        CategoryResult(key=c.key, label=c.label, score=c.score, maxScore=c.max_score, rationale=_rationale(c), evidence=c.evidence)
        for c in cats.values()
    ]
    overall = round(sum(c.score for c in cats.values())) if not insufficient else None
    stars = label = None
    if overall is not None:
        for band in rubric["stars"]:
            if overall >= band["min"]:
                stars, label = band["stars"], band["label"]
                break

    strengths = [f"{c.label}: {_strength_text(c.key)}" for c in cats.values() if c.ratio >= 0.75]
    weaknesses = [f"{c.label}: {_weak_text(c.key)}" for c in cats.values() if c.ratio < 0.45]
    recs = [_rec_text(c.key) for c in sorted(cats.values(), key=lambda c: c.ratio) if c.ratio < 0.7][:5]
    if not s.hasPitchDeck:
        recs.append("Upload a pitch deck so investors can review your story in depth.")
    if not any_verified:
        recs.append("Request verification of key metrics to raise assessment confidence.")
    if insufficient:
        recs.insert(0, f"Add the essential information ({', '.join(essential_missing) or 'more profile detail'}) to receive an overall score.")

    return AssessmentResult(
        status="INSUFFICIENT_DATA" if insufficient else "COMPLETED",
        overallScore=overall,
        stars=stars,
        label=label,
        evidenceCompleteness=completeness,
        confidence=confidence,
        categories=categories,
        strengths=strengths,
        weaknesses=weaknesses,
        risks=risks,
        missingInformation=missing,
        recommendations=recs,
        suggestedInvestorTypes=_investor_types(stage),
        rubricVersion=rubric["version"],
        engine=ENGINE_NAME,
        assessedAt=datetime.now(timezone.utc).isoformat(),
        sourceReferences=["Founder-submitted profile data on FounderMatch AI"] + (["Platform-verified metrics"] if any_verified else []),
    )


def _rationale(c: Cat) -> str:
    good = [e.note for e in c.evidence if e.source != "MISSING"]
    gaps = [e.note for e in c.evidence if e.source == "MISSING"]
    parts = [f"Scored {c.score:g}/{c.max_score} ({c.ratio * 100:.0f}% of criteria met)."]
    if good:
        parts.append("Signals: " + "; ".join(good[:3]) + ".")
    if gaps:
        parts.append("Gaps: " + "; ".join(gaps[:3]) + ".")
    return " ".join(parts)


def _strength_text(key: str) -> str:
    return {
        "problem_solution": "the problem and solution are clearly articulated.",
        "market": "the market opportunity is well defined and quantified.",
        "traction": "traction is strong for the current stage.",
        "business_model": "monetisation is clear and evidenced.",
        "differentiation": "differentiation and the competitive landscape are well understood.",
        "team": "the team appears well prepared to execute.",
        "financial": "finances look sustainable with healthy runway.",
    }[key]


def _weak_text(key: str) -> str:
    return {
        "problem_solution": "the problem or solution needs a sharper, more specific description.",
        "market": "market size and target segment are not yet well evidenced.",
        "traction": "customer validation is limited for the current stage.",
        "business_model": "the business and revenue model need more detail.",
        "differentiation": "differentiation versus competitors is unclear.",
        "team": "team background and capacity are under-documented.",
        "financial": "financial sustainability is not yet demonstrated.",
    }[key]


def _rec_text(key: str) -> str:
    return {
        "problem_solution": "Describe the customer pain point with specifics (who, how often, cost) and how your solution removes it.",
        "market": "Quantify your market (TAM/SAM/SOM) with sources and define your beachhead customer segment.",
        "traction": "Validate demand through additional customer interviews, pilots or paid trials, and report the results.",
        "business_model": "Explain pricing, unit economics and how revenue scales; improve recurring revenue evidence.",
        "differentiation": "Name your main competitors and explain what you do measurably better or differently.",
        "team": "Detail relevant founder experience and key hires planned with this round.",
        "financial": "Report monthly burn and runway and strengthen your financial assumptions.",
    }[key]


def _investor_types(stage: str) -> list[str]:
    return {
        "IDEA": ["ANGEL", "INCUBATOR", "ACCELERATOR"],
        "PRE_SEED": ["ANGEL", "ACCELERATOR", "MICRO_VC"],
        "SEED": ["MICRO_VC", "VENTURE_CAPITAL", "ANGEL"],
        "SERIES_A": ["VENTURE_CAPITAL", "CORPORATE_VC"],
        "SERIES_B_PLUS": ["VENTURE_CAPITAL", "CORPORATE_VC"],
    }[stage]
