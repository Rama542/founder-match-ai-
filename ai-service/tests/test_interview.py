"""Structured founder interview: question flow, adaptive follow-ups and the report."""

import os

from fastapi.testclient import TestClient

os.environ.setdefault("INTERNAL_TOKEN", "test-internal-token-123456")

from app.config import get_settings  # noqa: E402
from app.main import app  # noqa: E402
from app.services.interview_engine import TOPICS, InterviewState, InterviewTurn, build_report, next_question  # noqa: E402

get_settings.cache_clear()
client = TestClient(app)
H = {"x-internal-token": os.environ["INTERNAL_TOKEN"]}

STRONG = {
    "problem": "Smallholder farmers in Maharashtra lose 20-30% of their yield to crop disease every season. An agronomist visit costs ₹2,000, so 9 in 10 farmers never get a diagnosis and spray the wrong pesticide, wasting about ₹6,000 per acre.",
    "customer": "We sell to Farmer Producer Organisations such as Sahyadri Farms, which buy on behalf of 1,000 to 20,000 farmers each. There are 7,000 FPOs in India; our field sales team closes them in about 45 days, and acquiring one costs us roughly ₹40,000.",
    "solution": "Farmers take a photo in our vernacular app and get a diagnosis of 40 diseases in 10 seconds, plus a treatment plan. For example, a grape grower in Nashik caught downy mildew two weeks earlier than usual and saved the crop, instead of waiting for an agronomist.",
    "market": "Bottom-up: 140 million farming households, of which 30 million are in FPOs. At ₹49 per farmer per month that is ₹17,600 crore a year; our serviceable market in five states is about ₹4,200 crore, growing at 18% CAGR.",
    "traction": "We have 1,200 paying farmers across 14 FPOs, ₹2.6 lakh MRR, growing 14% month on month for six months, with 82% monthly retention. Two state agriculture departments have signed pilots.",
    "business_model": "B2B2C subscription: the FPO pays ₹49 per farmer per month. Gross margin is 78%, CAC per FPO is ₹40,000 and an FPO is worth about ₹6 lakh over three years, so LTV to CAC is 15x.",
    "competition": "Farmers today use Plantix, call local input dealers, or do nothing. Cropin and DeHaat focus on large agribusiness. We win because our model is trained on 2 million Indian field photos and we distribute through FPOs, which competitors do not.",
    "team": "I spent 8 years at Mahindra Agri building advisory products; my co-founder Priya was a machine learning engineer at Google for 6 years, and our third founder ran sales for Syngenta in Maharashtra. We have built and sold to this exact customer before.",
    "fundraising": "We are raising ₹5 crore seed for 18 months of runway. It funds expansion to 3 new states, 10,000 paying farmers and ₹15 lakh MRR, which sets us up for a Series A in 2028.",
}


def _answer_all(answer_for) -> InterviewState:
    state = InterviewState()
    for _ in range(40):
        nxt = next_question(state)
        if nxt.done:
            return state
        q = nxt.question
        a = answer_for(q)
        state.turns.append(InterviewTurn(topic=q.topic, question=q.text, followUp=q.followUp, answer=a, skipped=a is None))
    raise AssertionError("interview did not finish")


def test_first_question_is_the_problem():
    r = next_question(InterviewState())
    assert not r.done and r.question.topic == "problem" and not r.question.followUp
    assert r.totalTopics == len(TOPICS) == 9 and r.answeredTopics == 0


def test_strong_answers_need_no_follow_ups_and_score_high():
    state = _answer_all(lambda q: STRONG[q.topic])
    assert len(state.turns) == 9 and not any(t.followUp for t in state.turns)
    report = build_report(state)
    assert report.overallScore >= 80 and report.label == "Investor-ready"
    assert all(t.answered for t in report.topics)
    assert len(report.strengths) >= 3


def test_vague_answer_gets_one_targeted_follow_up():
    state = InterviewState(turns=[InterviewTurn(topic="problem", question="q", answer="Farming is hard.")])
    r = next_question(state)
    assert r.question.topic == "problem" and r.question.followUp
    assert "numbers" in r.question.text.lower()
    # After the follow-up the interview moves on, even if the second answer is still weak.
    state.turns.append(InterviewTurn(topic="problem", question=r.question.text, followUp=True, answer="A lot."))
    r2 = next_question(state)
    assert r2.question.topic == "customer" and r2.answeredTopics == 1


def test_names_follow_up_for_competition():
    state = _answer_all(lambda q: STRONG[q.topic] if q.topic != "competition" else "We are much better and faster than the other options available.")
    comp = [t for t in state.turns if t.topic == "competition"]
    assert len(comp) == 2 and comp[1].followUp
    assert "specific companies" in comp[1].question


def test_skipped_topics_score_zero_and_are_reported():
    state = _answer_all(lambda q: None if q.topic in ("market", "team") else STRONG[q.topic])
    assert len([t for t in state.turns if t.topic == "market"]) == 1  # a skipped topic gets no follow-up
    report = build_report(state)
    by_key = {t.key: t for t in report.topics}
    assert by_key["market"].score == 0 and not by_key["market"].answered
    assert "2 topics left unanswered" in report.summary
    assert report.overallScore < 80


def test_report_is_deterministic_and_bounded():
    state = _answer_all(lambda q: STRONG[q.topic])
    a, b = build_report(state), build_report(state)
    assert a == b
    assert 0 <= a.overallScore <= 100 and all(0 <= t.score <= t.maxScore for t in a.topics)
    assert "not a prediction" in a.disclaimer


def test_empty_interview_report_is_honest():
    report = build_report(InterviewState())
    assert report.overallScore == 0 and report.label == "Early draft" and not report.strengths


def test_unanswered_pending_question_is_rejected_by_the_api():
    body = {"turns": [{"topic": "problem", "question": "q", "answer": None}]}
    assert client.post("/internal/interview/next", json=body).status_code == 401
    r = client.post("/internal/interview/next", json=body, headers=H)
    assert r.status_code == 422 and r.json()["detail"]["code"] == "INVALID_INTERVIEW_STATE"


def test_api_flow():
    r = client.post("/internal/interview/next", json={"turns": []}, headers=H)
    assert r.status_code == 200 and r.json()["question"]["topic"] == "problem"
    r = client.post("/internal/interview/report", json={"turns": [{"topic": "problem", "question": "q", "answer": STRONG["problem"]}]}, headers=H)
    assert r.status_code == 200 and r.json()["topics"][0]["answered"] is True
