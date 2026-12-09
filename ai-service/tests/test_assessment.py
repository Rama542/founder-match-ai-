import copy

import pytest
from pydantic import ValidationError

from app.schemas.models import AssessmentRequest
from app.services.assessment_engine import assess, load_rubric
from app.services.evidence_validator import validate

FULL = {
    "startup": {
        "name": "AgroAI",
        "tagline": "AI-powered agricultural intelligence for smallholder farmers",
        "description": "AgroAI gives farmers crop-disease detection and yield forecasts from smartphone photos and satellite data.",
        "industries": ["agritech", "ai"],
        "stage": "SEED",
        "productStatus": "LAUNCHED",
        "teamSize": 9,
        "headquarters": "Pune, India",
        "problem": "Smallholder farmers in India lose 20-30% of crop yield to undetected disease and poor timing; agronomist access costs ₹2,000 per visit and is unavailable in 60% of villages.",
        "solution": "A vernacular mobile app that detects 40 crop diseases from a photo with 92% field-validated accuracy and sends weekly advisories combining satellite NDVI and weather data.",
        "targetMarket": "140 million farming households in India; serviceable market of ₹4,200 crore across 6 states for digital agronomy, growing at 18% CAGR.",
        "targetCustomers": "Smallholder farmers with 1-5 acres growing cotton, soybean and tomato, reached through farmer producer organisations.",
        "usp": "Only offline-capable diagnosis model trained on 1.2M locally labelled images in 9 Indian languages.",
        "competitors": "Plantix, Cropin, DeHaat",
        "businessModel": "B2B2C: subscription sold to farmer producer organisations and agri-input companies at ₹49 per farmer per month.",
        "revenueModel": "Recurring subscription per farmer seat plus commission on input marketplace orders.",
        "fundingRequired": 5000000,
        "fundingRaised": 1500000,
        "currency": "INR",
        "website": "https://agroai.example",
        "hasPitchDeck": True,
        "productImageCount": 3,
        "founderIntro": "Agronomist turned engineer building for farmers I grew up with.",
    },
    "metrics": {"mrr": 260000, "activeCustomers": 1200, "revenueGrowthPct": 14, "monthlyExpenses": 400000, "runwayMonths": 14, "retentionPct": 82},
    "founder": {"headline": "Founder & CEO", "experience": "8 years at an agritech major leading field operations across 3 states, previously ML engineer building computer-vision models for crop analytics.", "education": "B.Tech, IIT Kharagpur", "skills": ["ML", "Agronomy", "Sales"], "linkedinUrl": "https://linkedin.com/in/x"},
}


def req(data=None, **overrides) -> AssessmentRequest:
    d = copy.deepcopy(data or FULL)
    for path, value in overrides.items():
        section, key = path.split("__")
        if value is None:
            d[section].pop(key, None)
        else:
            d[section][key] = value
    return AssessmentRequest(**d)


def test_rubric_sums_to_100():
    assert sum(c["maxScore"] for c in load_rubric()["categories"]) == 100


def test_full_profile_scores_within_bounds_and_maps_stars():
    r = assess(req())
    assert r.status == "COMPLETED"
    assert 0 <= r.overallScore <= 100
    assert all(0 <= c.score <= c.maxScore for c in r.categories)
    assert abs(sum(c.score for c in r.categories) - r.overallScore) <= 1
    band = next(b for b in load_rubric()["stars"] if r.overallScore >= b["min"])
    assert r.stars == band["stars"]
    assert r.overallScore >= 70, r.overallScore  # strong, complete profile


def test_reproducible():
    a, b = assess(req()), assess(req())
    assert a.overallScore == b.overallScore
    assert [c.score for c in a.categories] == [c.score for c in b.categories]


def test_missing_essentials_returns_insufficient_data_without_score():
    r = assess(req(startup__problem=None, startup__solution=None))
    assert r.status == "INSUFFICIENT_DATA"
    assert r.overallScore is None and r.stars is None
    assert any("problem" in rec.lower() for rec in r.recommendations)


def test_minimal_profile_is_insufficient():
    r = assess(AssessmentRequest(startup={"name": "X"}))
    assert r.status == "INSUFFICIENT_DATA"
    assert r.overallScore is None
    assert r.confidence == "LOW"


def test_idea_stage_not_penalised_for_missing_revenue():
    base = copy.deepcopy(FULL)
    base["startup"]["stage"] = "IDEA"
    base["startup"]["productStatus"] = "CONCEPT"
    base["metrics"] = None
    idea = assess(AssessmentRequest(**base))
    assert idea.status == "COMPLETED"
    traction = next(c for c in idea.categories if c.key == "traction")
    assert traction.score >= 0.4 * traction.maxScore
    assert "Monthly recurring revenue" not in idea.missingInformation


def test_seed_stage_without_revenue_is_flagged_missing():
    base = copy.deepcopy(FULL)
    base["metrics"]["mrr"] = None
    r = assess(AssessmentRequest(**base))
    assert "Monthly recurring revenue" in r.missingInformation


def test_evidence_sources_distinguish_missing_reported_verified():
    r = assess(req())
    sources = {e.source for c in r.categories for e in c.evidence}
    assert "FOUNDER_REPORTED" in sources and "AI_INTERPRETATION" in sources
    assert "VERIFIED" not in sources
    d = copy.deepcopy(FULL)
    d["metrics"]["verified"] = True
    rv = assess(AssessmentRequest(**d))
    assert "VERIFIED" in {e.source for c in rv.categories for e in c.evidence}
    assert rv.confidence == "HIGH"


def test_unverified_complete_profile_confidence_capped_at_medium():
    assert assess(req()).confidence == "MEDIUM"


def test_short_runway_is_a_risk():
    r = assess(req(metrics__runwayMonths=3))
    assert any("runway" in x.lower() for x in r.risks)


def test_invalid_input_rejected():
    with pytest.raises(ValidationError):
        AssessmentRequest(startup={"name": "X", "stage": "SERIES_Z"})
    with pytest.raises(ValidationError):
        AssessmentRequest(startup={"name": "X"}, metrics={"mrr": -5})


def test_evidence_validator_flags_inconsistent_arr():
    d = copy.deepcopy(FULL)
    d["metrics"]["arr"] = 100
    assert any("ARR" in w for w in validate(AssessmentRequest(**d)))


def test_no_success_prediction_fields():
    r = assess(req()).model_dump()
    assert not any("probab" in k.lower() or "success" in k.lower() for k in r)
