"""Consistency checks on founder-reported figures.

These never change the rubric score; they surface internal inconsistencies as risk
indicators so investors and founders can see where numbers need clarification.
"""

from app.schemas.models import AssessmentRequest


def validate(req: AssessmentRequest) -> list[str]:
    warnings: list[str] = []
    m, s = req.metrics, req.startup
    if m:
        if m.mrr and m.arr and abs(m.arr - 12 * m.mrr) > 0.25 * 12 * m.mrr:
            warnings.append("Reported ARR is inconsistent with 12× MRR — please clarify how ARR is calculated.")
        if m.monthlyExpenses and m.runwayMonths is not None and s.fundingRaised is not None:
            implied_cash = m.monthlyExpenses * m.runwayMonths
            if s.fundingRaised > 0 and implied_cash > 3 * s.fundingRaised + 12 * (m.mrr or 0):
                warnings.append("Stated runway implies more cash than the funding raised plus revenue suggests.")
        if (m.mrr or 0) > 0 and m.activeCustomers == 0:
            warnings.append("Recurring revenue is reported with zero active customers.")
        if m.customerGrowthPct is not None and m.customerGrowthPct > 500:
            warnings.append("Customer growth above 500% may reflect a very small base — provide absolute numbers.")
    if s.stage in ("SERIES_A", "SERIES_B_PLUS") and s.productStatus in ("CONCEPT", "PROTOTYPE"):
        warnings.append("Funding stage and product maturity appear inconsistent.")
    return warnings
