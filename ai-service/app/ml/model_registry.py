from __future__ import annotations

import json
from datetime import datetime, timezone
from pathlib import Path

import joblib


def save_model(model, metadata: dict, model_dir: Path) -> str:
    model_dir.mkdir(parents=True, exist_ok=True)
    version = datetime.now(timezone.utc).strftime("outcome-%Y%m%d%H%M%S")
    joblib.dump(model, model_dir / f"{version}.joblib")
    (model_dir / f"{version}.json").write_text(json.dumps({"version": version, **metadata}, indent=2), encoding="utf-8")
    return version


def latest_model_info(model_dir: Path) -> dict | None:
    if not model_dir.exists():
        return None
    metas = sorted(model_dir.glob("outcome-*.json"))
    if not metas:
        return None
    meta = json.loads(metas[-1].read_text(encoding="utf-8"))
    return {"version": meta["version"], "outcome": meta.get("outcome"), "syntheticData": meta.get("synthetic_data", False)}


def load_latest(model_dir: Path):
    metas = sorted(model_dir.glob("outcome-*.json")) if model_dir.exists() else []
    if not metas:
        return None, None
    meta = json.loads(metas[-1].read_text(encoding="utf-8"))
    return joblib.load(model_dir / f"{meta['version']}.joblib"), meta
