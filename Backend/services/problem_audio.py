"""Issue short-lived R2 GET links only for generated problem audio."""
import re
from functools import lru_cache
from urllib.parse import urlsplit

from botocore.auth import S3SigV4QueryAuth
from botocore.awsrequest import AWSRequest
from botocore.credentials import Credentials
from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class AudioConfigurationError(RuntimeError):
    pass


class AudioSettings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="R2_", env_file=".env", extra="ignore",
                                      hide_input_in_errors=True)
    account_id: str = Field(pattern=r"^[0-9a-f]{32}$")
    access_key_id: SecretStr = Field(min_length=1)
    secret_access_key: SecretStr = Field(min_length=1)
    bucket: str = Field(pattern=r"^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$")
    url_ttl_seconds: int = Field(default=3600, ge=60, le=604800)


@lru_cache(maxsize=1)
def _settings() -> AudioSettings:
    return AudioSettings()


def playback_url(value: str | None) -> str | None:
    if not value:
        return None
    if not re.fullmatch(r"problem-audio/[0-9a-f]{64}\.mp3", value):
        # Keep existing media links intact. Never sign arbitrary paths or URLs.
        if value.startswith("https://"):
            try:
                host = urlsplit(value).hostname
            except ValueError:
                return None
            if host and not host.rstrip(".").endswith((".amazonaws.com", ".r2.cloudflarestorage.com")):
                return value
        if value.startswith("/") and not value.startswith(("//", "/\\")):
            return value
        return None

    try:
        cfg = _settings()
    except ValueError:
        raise AudioConfigurationError("R2 playback configuration is missing or invalid") from None

    request = AWSRequest(
        method="GET",
        url=f"https://{cfg.account_id}.r2.cloudflarestorage.com/{cfg.bucket}/{value}",
    )
    credentials = Credentials(cfg.access_key_id.get_secret_value(),
                              cfg.secret_access_key.get_secret_value())
    S3SigV4QueryAuth(credentials, "s3", "auto", expires=cfg.url_ttl_seconds).add_auth(request)
    return request.url
