"""Support both the single-key setting and the existing OCI list."""
import os


def groq_api_key() -> str:
    for name in ("GROQ_API_KEY", "GROQ_API_KEYS"):
        for value in os.getenv(name, "").split(","):
            if value.strip():
                return value.strip()
    raise ValueError("No Groq API key configured")
