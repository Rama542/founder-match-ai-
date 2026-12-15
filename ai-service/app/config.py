from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    internal_token: str = ""
    # Pitch assistant provider: "openai" | "gemini" | "anthropic" | "openai_compatible" | "" (disabled)
    # "openai_compatible" (alias "ollama") targets any server speaking the OpenAI chat API, e.g. an
    # open-source model served by Ollama, vLLM or LM Studio, or hosted by Groq/Together/OpenRouter.
    assistant_provider: str = ""
    openai_compatible_base_url: str = ""  # e.g. http://ollama:11434/v1
    openai_compatible_api_key: str = ""  # optional; local servers usually need none
    openai_compatible_model: str = "llama3.2:3b"
    openai_api_key: str = ""
    openai_model: str = "gpt-4o-mini"
    gemini_api_key: str = ""
    gemini_model: str = "gemini-2.0-flash"
    anthropic_api_key: str = ""
    anthropic_model: str = "claude-sonnet-5-5"
    assistant_timeout_seconds: float = 45.0
    rubric_path: Path = Path(__file__).parent / "rubric.json"
    model_dir: Path = Path(__file__).parent.parent / "models"

    def configured_provider(self) -> str | None:
        p = self.assistant_provider.lower().strip()
        if p in ("openai_compatible", "ollama"):
            return "openai_compatible" if self.openai_compatible_base_url.strip() else None
        keys = {"openai": self.openai_api_key, "gemini": self.gemini_api_key, "anthropic": self.anthropic_api_key}
        return p if p in keys and keys[p] else None


@lru_cache
def get_settings() -> Settings:
    return Settings()
