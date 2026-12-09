import os

import numpy as np
import pandas as pd
import pytest
from fastapi.testclient import TestClient

os.environ["INTERNAL_TOKEN"] = "test-internal-token-123456"
os.environ["ASSISTANT_PROVIDER"] = ""

from app.config import get_settings  # noqa: E402
from app.main import app  # noqa: E402

get_settings.cache_clear()
client = TestClient(app)
H = {"x-internal-token": "test-internal-token-123456"}


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["rubricVersion"].startswith("rubric-")


def test_internal_endpoints_require_token():
    assert client.post("/internal/assessments", json={"startup": {"name": "X"}}).status_code == 401
    assert client.post("/internal/assessments", json={"startup": {"name": "X"}}, headers={"x-internal-token": "wrong"}).status_code == 401


def test_assessment_endpoint_validates_input():
    r = client.post("/internal/assessments", json={"startup": {"name": "X", "stage": "BOGUS"}}, headers=H)
    assert r.status_code == 422


def test_assessment_endpoint_returns_structured_result():
    r = client.post("/internal/assessments", json={"startup": {"name": "X"}}, headers=H)
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "INSUFFICIENT_DATA" and body["overallScore"] is None
    assert len(body["categories"]) == 7


def test_assistant_reports_not_configured_honestly():
    r = client.post("/internal/assistant/chat", json={"messages": [{"role": "user", "content": "hi"}]}, headers=H)
    assert r.status_code == 503
    assert r.json()["detail"]["code"] == "AI_PROVIDER_NOT_CONFIGURED"


def test_ml_pipeline_mechanics_on_synthetic_data(tmp_path):
    """Verifies pipeline mechanics only. Synthetic data — NOT a real-world result."""
    from app.ml.inference import predict_outcome_probability
    from app.ml.training import train

    rng = np.random.default_rng(0)
    n = 400
    df = pd.DataFrame({
        "industry": rng.choice(["ai", "fintech", "agritech"], n),
        "funding_stage": rng.choice(["SEED", "SERIES_A"], n),
        "team_size": rng.integers(1, 40, n),
        "revenue": rng.gamma(2, 100000, n),
        "runway_months": rng.integers(1, 30, n).astype(float),
        "founded_date": pd.date_range("2010-01-01", periods=n, freq="W"),
    })
    df.loc[rng.choice(n, 40, replace=False), "runway_months"] = np.nan
    df["outcome"] = (rng.random(n) < 0.3 + 0.02 * df["runway_months"].fillna(10)).astype(int)
    res = train(df, "outcome", "founded_date", "2015-06-01", tmp_path, source="synthetic unit-test data", synthetic=True)
    assert res["synthetic_data"] is True
    assert 0 <= res["holdout_evaluation"]["brier_score"] <= 1
    # Synthetic models are refused at inference time.
    assert predict_outcome_probability({"industry": "ai"}, tmp_path) is None


def test_ml_rejects_sensitive_attributes(tmp_path):
    from app.ml.training import train

    df = pd.DataFrame({"gender": ["f"] * 10, "outcome": [0, 1] * 5, "founded_date": pd.date_range("2010", periods=10)})
    with pytest.raises(ValueError, match="prohibited"):
        train(df, "outcome", "founded_date", "2010-01-05", tmp_path, source="x")
