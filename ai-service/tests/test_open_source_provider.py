"""The OpenAI-compatible provider used for self-hosted open-source models (Ollama, vLLM, ...)."""

import asyncio
import json

import httpx
import pytest
from fastapi import HTTPException

from app.config import Settings
from app.schemas.models import ChatMessage, ChatRequest
from app.services import pitch_assistant


def _settings(**kw) -> Settings:
    base = {"assistant_provider": "ollama", "openai_compatible_base_url": "http://ollama:11434/v1/", "openai_compatible_model": "llama3.2:3b"}
    return Settings(_env_file=None, **{**base, **kw})


_RealAsyncClient = httpx.AsyncClient


def _patch_transport(monkeypatch, handler):
    monkeypatch.setattr(pitch_assistant.httpx, "AsyncClient", lambda **kw: _RealAsyncClient(transport=httpx.MockTransport(handler), **kw))


REQ = ChatRequest(messages=[ChatMessage(role="user", content="Review my pitch")])


def test_provider_requires_a_base_url():
    assert _settings().configured_provider() == "openai_compatible"
    assert _settings(openai_compatible_base_url="").configured_provider() is None
    assert _settings(assistant_provider="openai_compatible").configured_provider() == "openai_compatible"


def test_calls_the_openai_compatible_endpoint(monkeypatch):
    seen = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["url"] = str(request.url)
        seen["auth"] = request.headers.get("authorization")
        seen["body"] = json.loads(request.content)
        return httpx.Response(200, json={"choices": [{"message": {"content": "Tighten the problem slide."}}]})

    _patch_transport(monkeypatch, handler)
    r = asyncio.run(pitch_assistant.chat(REQ, _settings()))
    assert r.reply == "Tighten the problem slide." and r.provider == "openai_compatible" and r.model == "llama3.2:3b"
    assert seen["url"] == "http://ollama:11434/v1/chat/completions"
    assert seen["auth"] is None  # no key configured → no Authorization header
    assert seen["body"]["model"] == "llama3.2:3b"
    assert seen["body"]["messages"][0]["role"] == "system"
    assert seen["body"]["messages"][-1] == {"role": "user", "content": "Review my pitch"}

    _patch_transport(monkeypatch, handler)
    asyncio.run(pitch_assistant.chat(REQ, _settings(openai_compatible_api_key="k-123")))
    assert seen["auth"] == "Bearer k-123"


def test_unreachable_model_server_is_reported_not_crashed(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("connection refused", request=request)

    _patch_transport(monkeypatch, handler)
    with pytest.raises(HTTPException) as e:
        asyncio.run(pitch_assistant.chat(REQ, _settings()))
    assert e.value.status_code == 502 and e.value.detail["code"] == "AI_PROVIDER_ERROR"
