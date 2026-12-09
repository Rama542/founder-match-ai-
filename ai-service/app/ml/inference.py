"""Inference helper for a trained outcome model.

Not wired into live assessments: a model is only exposed to users after it has been
trained on a licensed real-world dataset and its holdout evaluation has been reviewed.
Models flagged `synthetic_data: true` are refused.
"""

from __future__ import annotations

from pathlib import Path

import pandas as pd

from app.ml.model_registry import load_latest


def predict_outcome_probability(features: dict, model_dir: Path) -> dict | None:
    model, meta = load_latest(model_dir)
    if model is None or meta.get("synthetic_data"):
        return None
    cols = meta["features"]["categorical"] + meta["features"]["numeric"]
    row = pd.DataFrame([{c: features.get(c) for c in cols}])
    p = float(model.predict_proba(row)[:, 1][0])
    return {"probability": p, "outcome": meta["outcome"], "modelVersion": meta["version"], "note": "Statistical estimate from historical data; not a guarantee."}
