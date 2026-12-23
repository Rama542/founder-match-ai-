"""Structured founder interview: the questions an early-stage investor asks, adaptive follow-ups,
and a transparent report.

Deterministic and explainable. Each answer is scored on observable signals (depth, concrete
numbers, named customers/competitors/examples, relevance to the question), so the same answers
always give the same report and no external model or key is needed. The score measures how
clearly and specifically the founder communicates, not whether the business will succeed.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

from pydantic import BaseModel, Field

ENGINE = "structured-interviewer-1.0"
MAX_TOPIC_SCORE = 10
FOLLOW_UP_BELOW = 6.0


@dataclass(frozen=True)
class Topic:
    key: str
    label: str
    question: str
    hint: str
    keywords: tuple[str, ...]
    wants_numbers: bool
    wants_names: bool
    numbers_follow_up: str
    names_follow_up: str
    advice: str


TOPICS: tuple[Topic, ...] = (
    Topic(
        "problem", "Problem",
        "What problem are you solving, and who feels it most painfully today?",
        "Describe a real person or business, how often the problem happens and what it costs them.",
        ("problem", "pain", "cost", "lose", "waste", "hours", "struggle", "manual", "expensive", "frustrat"),
        True, False,
        "How big is that pain in numbers? For example hours lost per week, money wasted, or how often it happens.",
        "",
        "Anchor the problem in one specific customer and quantify the pain (time, money or frequency).",
    ),
    Topic(
        "customer", "Target customer",
        "Who exactly is your customer, and how do you reach them?",
        "Name the segment, the buyer's role, and the channel that works best so far.",
        ("customer", "user", "buyer", "segment", "smb", "enterprise", "consumer", "channel", "sales", "reach", "acquire"),
        True, True,
        "How many of these customers exist, and what does it cost you to acquire one?",
        "Can you name a customer type or an actual customer you have spoken to, and the channel that reached them?",
        "Define the ideal customer profile precisely and say which acquisition channel is proven.",
    ),
    Topic(
        "solution", "Solution",
        "How does your product solve the problem, and why is it better than what people do today?",
        "Explain how it works and the before/after for the customer.",
        ("product", "platform", "app", "solve", "automat", "feature", "build", "works", "instead", "better", "faster"),
        False, False,
        "",
        "",
        "Show the before/after: what the customer does today versus with your product, with one concrete example.",
    ),
    Topic(
        "market", "Market size",
        "How large is the market, and how did you estimate it?",
        "Give a bottom-up estimate: number of customers multiplied by what each pays.",
        ("market", "tam", "sam", "som", "billion", "crore", "million", "lakh", "size", "cagr", "growing"),
        True, False,
        "Can you build the estimate bottom-up: how many customers, multiplied by how much each pays per year?",
        "",
        "Replace top-down figures with a bottom-up calculation (customers × annual price) and cite your source.",
    ),
    Topic(
        "traction", "Traction",
        "What traction do you have so far: users, customers, revenue or pilots?",
        "Share the numbers: customers, MRR, growth rate, retention, or signed pilots and letters of intent.",
        ("customer", "user", "revenue", "mrr", "arr", "growth", "pilot", "paying", "retention", "signed", "waitlist", "loi"),
        True, False,
        "What are the actual numbers? For example paying customers, monthly revenue and month-on-month growth.",
        "",
        "Lead with your strongest metric and its growth rate; if pre-revenue, cite pilots, LOIs or waitlist numbers.",
    ),
    Topic(
        "business_model", "Business model",
        "How do you make money? Walk me through pricing and unit economics.",
        "Say who pays, how much, how often, and roughly what it costs you to serve and acquire them.",
        ("price", "pricing", "subscription", "commission", "fee", "margin", "per month", "per year", "ltv", "cac", "revenue", "pay"),
        True, False,
        "What is the price point, and how does it compare with the cost of acquiring and serving a customer?",
        "",
        "State price, gross margin and CAC vs. LTV, even as estimates, so investors can see the model works.",
    ),
    Topic(
        "competition", "Competition",
        "Who are your competitors or alternatives, and why will you win?",
        "Name them, including 'doing nothing' or spreadsheets, and give your one durable advantage.",
        ("competitor", "competition", "alternative", "unlike", "versus", "vs", "advantage", "moat", "differen", "better"),
        False, True,
        "",
        "Which specific companies or tools do customers use today instead of you?",
        "Name the real alternatives and explain one advantage that is hard to copy (data, distribution, cost, IP).",
    ),
    Topic(
        "team", "Team",
        "Why is your team the right one to build this?",
        "Mention relevant experience, domain insight, and who covers product, tech and sales.",
        ("founder", "team", "experience", "years", "built", "worked", "engineer", "background", "previously", "co-founder", "expertise"),
        True, True,
        "How many years of relevant experience does the team have, and what did you build or achieve before?",
        "Who is on the founding team, and what was each person's most relevant previous role?",
        "Connect each founder's past experience directly to this problem and show the team covers build and sell.",
    ),
    Topic(
        "fundraising", "Fundraising",
        "How much are you raising, and what will that money achieve?",
        "Give the amount, runway, and the milestones it gets you to before the next round.",
        ("raise", "raising", "round", "runway", "months", "milestone", "hire", "use of funds", "seed", "series", "invest"),
        True, False,
        "What exact amount are you raising, how many months of runway does it give, and which milestones will you hit?",
        "",
        "Tie the raise to runway in months and two or three measurable milestones for the next round.",
    ),
)
TOPIC_BY_KEY = {t.key: t for t in TOPICS}

_NUMBER = re.compile(r"(?:[₹$€£]\s?\d|\d[\d,.]*\s?(?:%|k\b|m\b|mn\b|bn\b|x\b|lakh|crore|million|billion|cr\b|l\b)|\b\d[\d,.]*\b)", re.I)
_WORD = re.compile(r"[A-Za-z0-9₹$%']+")
_EXAMPLE = re.compile(r"\b(for example|for instance|e\.g\.|such as|like when|one customer|case study)\b", re.I)


class InterviewTurn(BaseModel):
    topic: str = Field(max_length=32)
    question: str = Field(max_length=1000)
    answer: str | None = Field(default=None, max_length=5000)
    followUp: bool = False
    skipped: bool = False


class InterviewState(BaseModel):
    turns: list[InterviewTurn] = Field(default_factory=list, max_length=40)


class NextQuestion(BaseModel):
    topic: str
    label: str
    text: str
    hint: str
    followUp: bool


class NextResponse(BaseModel):
    done: bool
    question: NextQuestion | None
    answeredTopics: int
    totalTopics: int


class TopicResult(BaseModel):
    key: str
    label: str
    score: float
    maxScore: int
    answered: bool
    feedback: str
    signals: dict[str, int | bool]


class InterviewReport(BaseModel):
    overallScore: int
    label: str
    summary: str
    topics: list[TopicResult]
    strengths: list[str]
    improvements: list[str]
    engine: str
    disclaimer: str


@dataclass
class _Signals:
    words: int
    numbers: int
    names: int
    keywords: int
    examples: int


def _proper_nouns(text: str) -> int:
    """Capitalised words that do not start a sentence: a rough proxy for named companies, people, places."""
    count = 0
    for sentence in re.split(r"[.!?\n]+", text):
        tokens = sentence.strip().split()
        for tok in tokens[1:]:
            w = tok.strip(",;:()\"'")
            if len(w) > 1 and w[0].isupper() and not w.isupper() and w.lower() not in {"i", "i'm", "i've"}:
                count += 1
    return count


def _signals(topic: Topic, text: str) -> _Signals:
    lower = text.lower()
    return _Signals(
        words=len(_WORD.findall(text)),
        numbers=len(_NUMBER.findall(text)),
        names=_proper_nouns(text),
        keywords=sum(1 for k in topic.keywords if k in lower),
        examples=len(_EXAMPLE.findall(text)),
    )


def _score(topic: Topic, s: _Signals) -> float:
    depth = 0.0 if s.words < 8 else 1.5 if s.words < 25 else 3.0 if s.words < 60 else 4.0
    numbers = 0.0 if s.numbers == 0 else 1.5 if s.numbers == 1 else 3.0
    if not topic.wants_numbers:
        numbers = min(3.0, numbers + 1.5)  # not required; any concreteness counts
    relevance = 0.0 if s.keywords == 0 else 1.0 if s.keywords == 1 else 2.0
    concrete = 1.0 if (s.names >= 1 if topic.wants_names else (s.names >= 1 or s.examples >= 1)) else 0.0
    if topic.wants_names and s.names >= 2:
        concrete = 1.0
    return round(min(MAX_TOPIC_SCORE, depth + numbers + relevance + concrete), 1)


def _topic_text(turns: list[InterviewTurn]) -> str:
    return "\n".join(t.answer for t in turns if t.answer and not t.skipped)


def _turns_for(state: InterviewState, key: str) -> list[InterviewTurn]:
    return [t for t in state.turns if t.topic == key]


def _follow_up(topic: Topic, s: _Signals) -> str:
    if topic.wants_numbers and s.numbers == 0 and topic.numbers_follow_up:
        return topic.numbers_follow_up
    if topic.wants_names and s.names == 0 and topic.names_follow_up:
        return topic.names_follow_up
    return f"Could you go one level deeper on that? {topic.hint}"


def next_question(state: InterviewState) -> NextResponse:
    answered = 0
    for topic in TOPICS:
        turns = _turns_for(state, topic.key)
        if not turns:
            return NextResponse(done=False, answeredTopics=answered, totalTopics=len(TOPICS),
                                question=NextQuestion(topic=topic.key, label=topic.label, text=topic.question, hint=topic.hint, followUp=False))
        if any(t.answer is None and not t.skipped for t in turns):
            raise ValueError(f"Topic {topic.key} has an unanswered question")
        main = turns[0]
        if not main.skipped and not any(t.followUp for t in turns):
            s = _signals(topic, _topic_text(turns))
            if _score(topic, s) < FOLLOW_UP_BELOW:
                return NextResponse(done=False, answeredTopics=answered, totalTopics=len(TOPICS),
                                    question=NextQuestion(topic=topic.key, label=topic.label, text=_follow_up(topic, s), hint=topic.hint, followUp=True))
        answered += 1
    return NextResponse(done=True, question=None, answeredTopics=answered, totalTopics=len(TOPICS))


def _feedback(topic: Topic, s: _Signals, score: float) -> str:
    if score >= 8:
        return "Clear and specific: this is the level of detail investors look for."
    gaps = []
    if s.words < 25:
        gaps.append("add more depth")
    if topic.wants_numbers and s.numbers == 0:
        gaps.append("put numbers on it")
    if topic.wants_names and s.names == 0:
        gaps.append("name specific customers, companies or people")
    if s.keywords == 0:
        gaps.append("answer the question more directly")
    detail = "; ".join(gaps) if gaps else "sharpen it with one concrete example"
    sentence = f"Good start; {detail}" if score >= 6 else detail[0].upper() + detail[1:]
    return f"{sentence}. {topic.advice}"


def build_report(state: InterviewState) -> InterviewReport:
    results: list[TopicResult] = []
    for topic in TOPICS:
        turns = _turns_for(state, topic.key)
        text = _topic_text(turns)
        if not text:
            results.append(TopicResult(key=topic.key, label=topic.label, score=0, maxScore=MAX_TOPIC_SCORE, answered=False,
                                       feedback=f"Not answered. {topic.advice}", signals={}))
            continue
        s = _signals(topic, text)
        score = _score(topic, s)
        results.append(TopicResult(
            key=topic.key, label=topic.label, score=score, maxScore=MAX_TOPIC_SCORE, answered=True,
            feedback=_feedback(topic, s, score),
            signals={"words": s.words, "numbers": s.numbers, "namedEntities": s.names, "relevant": s.keywords > 0},
        ))

    total = sum(r.score for r in results)
    overall = round(total / (MAX_TOPIC_SCORE * len(TOPICS)) * 100)
    label = "Investor-ready" if overall >= 80 else "Solid" if overall >= 60 else "Needs sharpening" if overall >= 40 else "Early draft"
    ranked = sorted(results, key=lambda r: r.score, reverse=True)
    strengths = [f"{r.label}: clear and specific answer" for r in ranked if r.score >= 7][:4]
    improvements = [f"{r.label}: {TOPIC_BY_KEY[r.key].advice}" for r in sorted(results, key=lambda r: r.score) if r.score < 6][:5]
    skipped = sum(1 for r in results if not r.answered)
    best = ranked[0].label if ranked and ranked[0].score > 0 else None
    summary = (
        f"You scored {overall}/100 on interview clarity ({label.lower()})."
        + (f" Your strongest answer was on {best.lower()}." if best else "")
        + (f" {skipped} topic{'s' if skipped != 1 else ''} left unanswered." if skipped else "")
        + (" Work through the improvements below before investor meetings." if improvements else " You are ready to take these answers into investor meetings.")
    )
    return InterviewReport(
        overallScore=overall, label=label, summary=summary, topics=results, strengths=strengths, improvements=improvements,
        engine=ENGINE,
        disclaimer="This score measures how clearly and specifically you answered common investor questions. It is not a prediction of startup success or investment advice.",
    )
