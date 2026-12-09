from typing import Literal

from pydantic import BaseModel, Field

Stage = Literal["IDEA", "PRE_SEED", "SEED", "SERIES_A", "SERIES_B_PLUS"]
ProductStatus = Literal["CONCEPT", "PROTOTYPE", "MVP", "LAUNCHED", "SCALING"]
EvidenceSource = Literal["FOUNDER_REPORTED", "VERIFIED", "MISSING", "AI_INTERPRETATION"]


class StartupInput(BaseModel):
    name: str = Field(max_length=200)
    tagline: str | None = Field(default=None, max_length=500)
    description: str | None = Field(default=None, max_length=10000)
    industries: list[str] = Field(default_factory=list, max_length=20)
    stage: Stage | None = None
    productStatus: ProductStatus | None = None
    foundedAt: str | None = None
    teamSize: int | None = Field(default=None, ge=0, le=1_000_000)
    headquarters: str | None = Field(default=None, max_length=200)
    problem: str | None = Field(default=None, max_length=10000)
    solution: str | None = Field(default=None, max_length=10000)
    targetMarket: str | None = Field(default=None, max_length=10000)
    targetCustomers: str | None = Field(default=None, max_length=5000)
    usp: str | None = Field(default=None, max_length=5000)
    competitors: str | None = Field(default=None, max_length=5000)
    businessModel: str | None = Field(default=None, max_length=5000)
    revenueModel: str | None = Field(default=None, max_length=5000)
    fundingRequired: float | None = Field(default=None, ge=0)
    fundingRaised: float | None = Field(default=None, ge=0)
    currency: str = Field(default="INR", min_length=3, max_length=3)
    website: str | None = None
    demoVideoUrl: str | None = None
    hasPitchDeck: bool = False
    productImageCount: int = Field(default=0, ge=0)
    founderIntro: str | None = Field(default=None, max_length=5000)


class MetricsInput(BaseModel):
    mrr: float | None = Field(default=None, ge=0)
    arr: float | None = Field(default=None, ge=0)
    activeCustomers: int | None = Field(default=None, ge=0)
    customerGrowthPct: float | None = None
    revenueGrowthPct: float | None = None
    monthlyExpenses: float | None = Field(default=None, ge=0)
    runwayMonths: int | None = Field(default=None, ge=0)
    retentionPct: float | None = Field(default=None, ge=0, le=100)
    verified: bool = False


class FounderInput(BaseModel):
    headline: str | None = None
    experience: str | None = Field(default=None, max_length=10000)
    education: str | None = Field(default=None, max_length=5000)
    skills: list[str] = Field(default_factory=list, max_length=50)
    linkedinUrl: str | None = None


class VerificationInput(BaseModel):
    startupVerified: bool = False
    metricsVerified: bool = False


class AssessmentRequest(BaseModel):
    startup: StartupInput
    metrics: MetricsInput | None = None
    founder: FounderInput = Field(default_factory=FounderInput)
    verification: VerificationInput = Field(default_factory=VerificationInput)


class Evidence(BaseModel):
    field: str
    source: EvidenceSource
    note: str


class CategoryResult(BaseModel):
    key: str
    label: str
    score: float
    maxScore: int
    rationale: str
    evidence: list[Evidence]


class AssessmentResult(BaseModel):
    status: Literal["COMPLETED", "INSUFFICIENT_DATA"]
    overallScore: int | None
    stars: int | None
    label: str | None
    evidenceCompleteness: float
    confidence: Literal["LOW", "MEDIUM", "HIGH"]
    categories: list[CategoryResult]
    strengths: list[str]
    weaknesses: list[str]
    risks: list[str]
    missingInformation: list[str]
    recommendations: list[str]
    suggestedInvestorTypes: list[str]
    rubricVersion: str
    engine: str
    assessedAt: str
    sourceReferences: list[str]


# ── Compatibility ──
class InvestorPrefs(BaseModel):
    id: str
    industries: list[str] = Field(default_factory=list)
    stages: list[str] = Field(default_factory=list)
    minInvestment: float | None = None
    maxInvestment: float | None = None
    currency: str = "INR"
    thesis: str | None = None
    geographies: list[str] = Field(default_factory=list)
    location: str | None = None


class StartupFeatures(BaseModel):
    id: str
    industries: list[str] = Field(default_factory=list)
    stage: str | None = None
    fundingRequired: float | None = None
    currency: str = "INR"
    text: str = ""
    location: str | None = None


class Pair(BaseModel):
    investor: InvestorPrefs
    startup: StartupFeatures


class CompatibilityBatchRequest(BaseModel):
    pairs: list[Pair] = Field(max_length=1000)


class Compatibility(BaseModel):
    investorId: str
    startupId: str
    score: int
    eligible: bool
    breakdown: dict[str, float]
    reasons: list[str]
    matchedIndustries: list[str]
    matchedStages: list[str]


class CompatibilityBatchResponse(BaseModel):
    results: list[Compatibility]


# ── Assistant ──
class ChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=20000)


class ChatRequest(BaseModel):
    messages: list[ChatMessage] = Field(min_length=1, max_length=40)
    context: str | None = Field(default=None, max_length=20000)


class ChatResponse(BaseModel):
    reply: str
    provider: str
    model: str
