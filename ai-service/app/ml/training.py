"""Optional historical outcome model training.

Usage (requires a properly licensed dataset you are allowed to use):

    python -m app.ml.training --data datasets/startups.csv --outcome survived_3y \
        --date-col founded_date --cutoff 2019-01-01 --source "Licensed provider X, 2025 extract"

The outcome must be defined BEFORE training (e.g. "company still operating 3 years after
founding"). Feature values must be measured as of the observation date — never after the
outcome window — to avoid leakage. No model is trained automatically and none ships with
this repository; until a validated model exists, assessments use the rubric engine only.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import pandas as pd
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import StratifiedKFold, cross_val_score
from sklearn.pipeline import Pipeline

from app.ml.evaluation import evaluate
from app.ml.model_registry import save_model
from app.ml.preprocessing import add_engineered, available_features, build_preprocessor, temporal_split, validate_columns


def train(df: pd.DataFrame, outcome: str, date_col: str, cutoff: str, model_dir: Path, source: str, synthetic: bool = False) -> dict:
    validate_columns(df, outcome, date_col)
    df = add_engineered(df.dropna(subset=[outcome]))
    cat, num = available_features(df)
    num = num + [c for c in ("burn_coverage", "log_revenue") if c in df.columns]
    if not cat and not num:
        raise ValueError("No usable feature columns found.")
    train_df, test_df = temporal_split(df, date_col, cutoff)
    X_tr, y_tr = train_df[cat + num], train_df[outcome].astype(int)
    X_te, y_te = test_df[cat + num], test_df[outcome].astype(int)

    candidates = {
        "logistic_regression": LogisticRegression(max_iter=2000, class_weight="balanced"),
        "random_forest": RandomForestClassifier(n_estimators=300, min_samples_leaf=5, class_weight="balanced", random_state=42),
    }
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
    cv_scores = {}
    for name, est in candidates.items():
        pipe = Pipeline([("prep", build_preprocessor(cat, num)), ("model", est)])
        cv_scores[name] = float(cross_val_score(pipe, X_tr, y_tr, cv=cv, scoring="roc_auc").mean())
    best = max(cv_scores, key=cv_scores.get)

    # Probability calibration (isotonic needs enough data; sigmoid is safer for small sets).
    method = "isotonic" if len(X_tr) >= 1000 else "sigmoid"
    model = CalibratedClassifierCV(Pipeline([("prep", build_preprocessor(cat, num)), ("model", candidates[best])]), method=method, cv=5)
    model.fit(X_tr, y_tr)
    report = evaluate(y_te, model.predict_proba(X_te)[:, 1])
    meta = {
        "outcome": outcome,
        "date_column": date_col,
        "temporal_cutoff": cutoff,
        "features": {"categorical": cat, "numeric": num},
        "selected_model": best,
        "cv_roc_auc_train": cv_scores,
        "holdout_evaluation": report,
        "calibration_method": method,
        "data_source": source,
        "synthetic_data": synthetic,
        "train_rows": len(X_tr),
        "test_rows": len(X_te),
    }
    version = save_model(model, meta, model_dir)
    return {"version": version, **meta}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", required=True, type=Path)
    ap.add_argument("--outcome", required=True)
    ap.add_argument("--date-col", required=True)
    ap.add_argument("--cutoff", required=True)
    ap.add_argument("--source", required=True, help="Dataset provenance and licence")
    ap.add_argument("--model-dir", type=Path, default=Path(__file__).parents[2] / "models")
    args = ap.parse_args()
    if not args.data.exists():
        raise SystemExit(f"Dataset not found: {args.data}. No model was trained; the rubric engine remains the only assessment method.")
    result = train(pd.read_csv(args.data), args.outcome, args.date_col, args.cutoff, args.model_dir, args.source)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
