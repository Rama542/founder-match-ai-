from __future__ import annotations

import numpy as np
from sklearn.calibration import calibration_curve
from sklearn.metrics import average_precision_score, brier_score_loss, roc_auc_score


def evaluate(y_true, proba) -> dict:
    y_true = np.asarray(y_true)
    proba = np.asarray(proba)
    report = {
        "n": int(len(y_true)),
        "positive_rate": float(y_true.mean()),
        "brier_score": float(brier_score_loss(y_true, proba)),
    }
    if len(set(y_true)) > 1:
        report["roc_auc"] = float(roc_auc_score(y_true, proba))
        report["average_precision"] = float(average_precision_score(y_true, proba))
        frac_pos, mean_pred = calibration_curve(y_true, proba, n_bins=10, strategy="quantile")
        report["calibration"] = [{"predicted": float(p), "observed": float(o)} for p, o in zip(mean_pred, frac_pos)]
    return report
