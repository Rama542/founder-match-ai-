"""Feature engineering for the optional historical outcome model.

Deliberately excludes sensitive demographic attributes (gender, age, ethnicity, religion,
caste, nationality, founder name, photos). Only business characteristics are used.
"""

from __future__ import annotations

import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler

CATEGORICAL = ["industry", "funding_stage", "business_model", "product_maturity"]
NUMERIC = [
    "team_size", "founder_experience_years", "revenue", "revenue_growth_pct", "customer_growth_pct",
    "customer_retention_pct", "operating_expenses", "runway_months", "total_funding_raised", "funding_rounds",
]
PROHIBITED = {"gender", "age", "ethnicity", "race", "religion", "caste", "nationality", "founder_name", "photo_url", "marital_status"}


def validate_columns(df: pd.DataFrame, outcome: str, date_col: str) -> None:
    leaked = PROHIBITED & set(c.lower() for c in df.columns)
    if leaked:
        raise ValueError(f"Dataset contains prohibited sensitive attributes: {sorted(leaked)}. Remove them before training.")
    missing = [c for c in [outcome, date_col] if c not in df.columns]
    if missing:
        raise ValueError(f"Dataset is missing required columns: {missing}")
    if not set(df[outcome].dropna().unique()) <= {0, 1}:
        raise ValueError("Outcome column must be binary (0/1) and defined before training.")


def available_features(df: pd.DataFrame) -> tuple[list[str], list[str]]:
    return [c for c in CATEGORICAL if c in df.columns], [c for c in NUMERIC if c in df.columns]


def add_engineered(df: pd.DataFrame) -> pd.DataFrame:
    out = df.copy()
    if {"revenue", "operating_expenses"} <= set(out.columns):
        out["burn_coverage"] = out["revenue"] / out["operating_expenses"].replace(0, np.nan)
    if "revenue" in out.columns:
        out["log_revenue"] = np.log1p(out["revenue"].clip(lower=0))
    return out


def build_preprocessor(categorical: list[str], numeric: list[str]) -> ColumnTransformer:
    return ColumnTransformer(
        [
            ("cat", Pipeline([("impute", SimpleImputer(strategy="constant", fill_value="unknown")), ("onehot", OneHotEncoder(handle_unknown="ignore", min_frequency=5))]), categorical),
            # add_indicator keeps "was missing" as an explicit signal instead of silently imputing.
            ("num", Pipeline([("impute", SimpleImputer(strategy="median", add_indicator=True)), ("scale", StandardScaler())]), numeric),
        ]
    )


def temporal_split(df: pd.DataFrame, date_col: str, cutoff: str) -> tuple[pd.DataFrame, pd.DataFrame]:
    """Train on companies observed before `cutoff`, test on later ones (avoids look-ahead bias)."""
    dates = pd.to_datetime(df[date_col], errors="coerce")
    train, test = df[dates < cutoff], df[dates >= cutoff]
    if len(train) < 50 or len(test) < 20:
        raise ValueError(f"Not enough rows for a temporal split at {cutoff} (train={len(train)}, test={len(test)}).")
    return train, test
