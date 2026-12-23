# AI methodology

FounderMatch has three AI components with different guarantees:

| Component | Technique | Where it runs | Deterministic? |
|---|---|---|---|
| Startup assessment | Transparent rubric (rules + text heuristics) | Our FastAPI service | Yes |
| Investor compatibility | Weighted structured matching + TF-IDF thesis similarity | Our FastAPI service | Yes |
| Pitch assistant | LLM (OpenAI / Gemini / Anthropic, configurable) | External provider, **only with consent** for startup data | No |

## 1. Startup assessment (rubric v1.0.0)
`ai-service/app/services/assessment_engine.py`, configured by `ai-service/app/rubric.json`.

| Category | Max | Main signals |
|---|---|---|
| Problem & solution clarity | 15 | substance and specificity of problem/solution text; defined customer |
| Market opportunity | 20 | market description; quantified size (TAM/SAM/₹/%/CAGR); industry; segment |
| Traction & validation | 20 | product maturity vs stage norm; customers vs stage benchmark (log-scaled); MRR vs benchmark (seed+); growth |
| Business model | 15 | business/revenue model clarity; identifiable monetisation; revenue validation (seed+) |
| Differentiation | 10 | USP; named competitors; public demo/website |
| Team & execution | 10 | founder experience; team size vs stage; education/skills; LinkedIn/intro |
| Financial sustainability | 10 | runway; burn coverage by revenue; funding ask and history disclosed |

### Fairness and stage awareness
- Benchmarks scale by stage (customers 0 → 10 → 100 → 1,000 → 10,000; MRR ₹0 → ₹0 → ₹2L → ₹25L → ₹2Cr; product Concept → Scaling).
- Idea and pre-seed startups are **not penalised for missing revenue**: revenue counts as a bonus there, and missing customers at the idea stage gets neutral credit.
- Currency conversion uses approximate static FX rates (documented in `rubric.json`).
- No demographic or personal attributes are used.

### Honesty rules
- **Insufficient data:** if the problem, solution, stage or description is missing, or evidence completeness is under 35%, the status is `INSUFFICIENT_DATA` with **no overall score and no stars**, plus a list of what to add.
- **Evidence labels:** every sub-score lists evidence tagged `FOUNDER_REPORTED`, `VERIFIED`, `MISSING` or `AI_INTERPRETATION` (for text heuristics).
- **Confidence:** HIGH requires 80%+ completeness **and** verified data. Otherwise it's MEDIUM (60%+ completeness) or LOW.
- **Consistency checks:** `evidence_validator.py` flags contradictions (ARR vs 12×MRR, revenue with zero customers, runway inconsistent with funding, stage vs product maturity) as risk indicators without changing the score.
- **Reproducibility:** the same input always yields the same output, and this is tested.
- **History comparison:** the founder dashboard shows per-category score changes only against the nearest older completed assessment with the same nonempty rubric version, and only for categories with the same key and maximum score. Missing or incomparable history is not shown as a delta.
- **Investor view:** if the founder keeps financials confidential, investors without a match see only the numeric category scores, not the rationale.

**Stars:** 85–100 ★5 (Exceptional), 70–84 ★4 (Strong), 55–69 ★3 (Promising), 40–54 ★2 (Developing), below 40 ★1 (Early).

> The weights are initial product heuristics, not scientifically validated success probabilities. The score measures how complete and well-evidenced a profile is against explicit criteria. It does **not** predict success and is not investment advice. The UI states this on every assessment.

## 2. Investor compatibility
`ai-service/app/services/matchmaking_engine.py`.

**Score** = 30% industry + 25% stage + 20% amount + 15% thesis + 10% geography.

| Factor | Scoring |
|---|---|
| Industry | Any overlap scores 0.75–1.0 (more overlap scores higher); none scores 0. |
| Stage | Exact match 1.0; adjacent stage 0.4; otherwise 0. |
| Amount | 1.0 if the investor's ticket covers 10–100% of the raise (FX-normalised), decaying with distance outside that band. |
| Thesis | TF-IDF (1–2-grams) cosine similarity between the thesis and the startup text, scaled so cosine ≥ 0.25 scores 1.0. |
| Geography | Investor markets vs startup location; "Global" matches everything. |

- **Unspecified preferences** score a neutral 0.5 (neither rewarded nor penalised).
- **Eligibility:** a sector **and** stage mismatch, or a hard ticket-size mismatch (< 0.2), makes the pair ineligible. Ineligible pairs are excluded from recommendations.
- **Explanations:** human-readable reasons, for example "Invests in AgriTech, AI", "Ticket size ₹25L–₹2Cr fits a ₹50L raise".
- **Outages:** if the AI service is down, discovery still works, unranked and labelled "compatibility unavailable". No score is invented.

## 3. Pitch assistant
- The provider and key are configured only in `ai-service/.env`. Without a key, the app shows **Configuration required**, never canned answers.
- Startup data is sent only when the founder enables "Include my startup profile". That requires `aiProcessingConsent` (an explicit dialog), which can be revoked in Settings → Privacy.
- The system prompt treats startup context as untrusted data (prompt-injection guard), forbids invented facts, and disclaims legal and investment advice.
- Rate limit: 60 requests per hour per user. The provider timeout is 45 s, and errors map to clear codes.
- Streaming is not implemented; the app shows a thinking indicator.

## 4. Founder interview (structured-interviewer-1.0)
- Nine topics in the order an early-stage investor asks them: problem, target customer, solution, market size, traction, business model, competition, team, fundraising (`ai-service/app/services/interview_engine.py`).
- Each answer is scored 0–10 on observable signals only: depth (word count), concrete numbers (amounts, %, counts), named customers/competitors/people or worked examples, and relevance to the question. Topics where numbers or names are expected weigh them.
- An answer below 6/10 gets **one** targeted follow-up (missing numbers → ask for them; missing names → ask which companies or people), then the interview moves on. Skipped topics score 0 and get no follow-up.
- The report gives an overall 0–100 clarity score (Investor-ready ≥ 80, Solid ≥ 60, Needs sharpening ≥ 40, Early draft), per-topic feedback, strengths and improvements. It is deterministic: the same answers always give the same report, with no external model or key.
- It measures how clearly and specifically the founder communicates, **not** the quality or prospects of the business; the rubric assessment (section 1) is separate. Founders can copy answers into their startup profile and then run that assessment.
- Interviews are private to the founder.

## 5. Optional outcome-modelling pipeline
`ai-service/app/ml/`: preprocessing (imputation with missing-indicators, one-hot encoding, scaling), a temporal train/test split (no look-ahead), 5-fold CV of logistic regression vs random forest, probability calibration (sigmoid or isotonic), evaluation (ROC-AUC, average precision, Brier score, calibration curve) and a versioned model registry.
- The outcome must be defined before training (e.g. `survived_3y`). Feature values must predate the outcome window.
- Sensitive attributes (gender, age, ethnicity, religion, caste, nationality, name, photo…) make training fail.
- **No dataset or trained model ships with this repo.** Unit tests exercise the pipeline mechanics on synthetic data only. Synthetic-data models are flagged and refused at inference. Assessments therefore use the rubric only.
