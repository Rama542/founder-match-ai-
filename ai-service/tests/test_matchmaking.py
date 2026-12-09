from app.schemas.models import InvestorPrefs, Pair, StartupFeatures
from app.services.matchmaking_engine import WEIGHTS, score_pairs

STARTUP = StartupFeatures(
    id="s1", industries=["agritech", "ai"], stage="SEED", fundingRequired=5_000_000, currency="INR",
    text="AI crop disease detection for smallholder farmers using satellite data and machine learning", location="Pune, India",
)


def inv(**kw) -> InvestorPrefs:
    base = dict(
        id="i1", industries=["agritech", "ai", "saas"], stages=["SEED", "SERIES_A"], minInvestment=2_500_000, maxInvestment=20_000_000,
        currency="INR", thesis="We back early-stage AI startups transforming agriculture and farmers' livelihoods with machine learning.", geographies=["India"],
    )
    base.update(kw)
    return InvestorPrefs(**base)


def test_weights_sum_to_one():
    assert abs(sum(WEIGHTS.values()) - 1) < 1e-9


def test_perfect_alignment_scores_high_with_reasons():
    [r] = score_pairs([Pair(investor=inv(), startup=STARTUP)])
    assert r.eligible and r.score >= 85
    assert set(r.matchedIndustries) == {"agritech", "ai"}
    assert r.matchedStages == ["SEED"]
    assert any("Invests in" in x for x in r.reasons)
    assert any("Ticket size" in x for x in r.reasons)


def test_sector_and_stage_mismatch_is_ineligible():
    [r] = score_pairs([Pair(investor=inv(industries=["biotech"], stages=["SERIES_B_PLUS"], thesis=None), startup=STARTUP)])
    assert not r.eligible
    assert r.score < 40


def test_ticket_too_large_reduces_amount_score():
    [r] = score_pairs([Pair(investor=inv(minInvestment=100_000_000, maxInvestment=500_000_000), startup=STARTUP)])
    assert r.breakdown["amount"] < 0.1 and not r.eligible


def test_currency_conversion_usd_ticket():
    [r] = score_pairs([Pair(investor=inv(currency="USD", minInvestment=25_000, maxInvestment=250_000), startup=STARTUP)])
    assert r.breakdown["amount"] == 1.0


def test_unspecified_preferences_are_neutral():
    [r] = score_pairs([Pair(investor=InvestorPrefs(id="i2"), startup=STARTUP)])
    assert all(v == 0.5 for v in r.breakdown.values())
    assert r.score == 50


def test_adjacent_stage_partial_credit():
    [r] = score_pairs([Pair(investor=inv(stages=["PRE_SEED"]), startup=STARTUP)])
    assert r.breakdown["stage"] == 0.4


def test_scores_bounded_and_deterministic():
    pairs = [Pair(investor=inv(id=f"i{i}", industries=[["ai"], ["fintech"], []][i % 3]), startup=STARTUP) for i in range(9)]
    a, b = score_pairs(pairs), score_pairs(pairs)
    assert [x.score for x in a] == [x.score for x in b]
    assert all(0 <= x.score <= 100 for x in a)
