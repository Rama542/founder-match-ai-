"""FounderMatch AI — internal AI microservice (FastAPI).

Only the Node.js backend calls these endpoints, authenticated with a shared internal
token. User authentication and authorization are handled by the backend.
"""

import hmac

from fastapi import Depends, FastAPI, Header, HTTPException

from app.config import Settings, get_settings
from app.ml.model_registry import latest_model_info
from app.schemas.models import (
    AssessmentRequest,
    AssessmentResult,
    ChatRequest,
    ChatResponse,
    CompatibilityBatchRequest,
    CompatibilityBatchResponse,
)
from app.services import assessment_engine, evidence_validator, interview_engine, matchmaking_engine, pitch_assistant

app = FastAPI(title="FounderMatch AI Service", version="1.0.0", docs_url="/docs")


def require_internal(x_internal_token: str = Header(default=""), settings: Settings = Depends(get_settings)) -> None:
    if not settings.internal_token or not hmac.compare_digest(x_internal_token, settings.internal_token):
        raise HTTPException(status_code=401, detail={"code": "UNAUTHORIZED", "message": "Invalid internal token"})


@app.get("/health")
def health(settings: Settings = Depends(get_settings)):
    return {
        "status": "ok",
        "rubricVersion": assessment_engine.load_rubric()["version"],
        "assistantProvider": settings.configured_provider(),
        "outcomeModel": latest_model_info(settings.model_dir),
    }


@app.post("/internal/assessments", response_model=AssessmentResult, dependencies=[Depends(require_internal)])
def create_assessment(req: AssessmentRequest) -> AssessmentResult:
    result = assessment_engine.assess(req)
    result.risks.extend(evidence_validator.validate(req))
    return result


@app.post("/internal/compatibility/batch", response_model=CompatibilityBatchResponse, dependencies=[Depends(require_internal)])
def compatibility_batch(req: CompatibilityBatchRequest) -> CompatibilityBatchResponse:
    return CompatibilityBatchResponse(results=matchmaking_engine.score_pairs(req.pairs))


@app.post("/internal/assistant/chat", response_model=ChatResponse, dependencies=[Depends(require_internal)])
async def assistant_chat(req: ChatRequest, settings: Settings = Depends(get_settings)) -> ChatResponse:
    return await pitch_assistant.chat(req, settings)


@app.post("/internal/interview/next", response_model=interview_engine.NextResponse, dependencies=[Depends(require_internal)])
def interview_next(state: interview_engine.InterviewState) -> interview_engine.NextResponse:
    try:
        return interview_engine.next_question(state)
    except ValueError as e:
        raise HTTPException(status_code=422, detail={"code": "INVALID_INTERVIEW_STATE", "message": str(e)})


@app.post("/internal/interview/report", response_model=interview_engine.InterviewReport, dependencies=[Depends(require_internal)])
def interview_report(state: interview_engine.InterviewState) -> interview_engine.InterviewReport:
    return interview_engine.build_report(state)
