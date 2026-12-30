"""Twelve-factor configuration: everything comes from environment variables."""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="APP_", env_file=".env", extra="ignore")

    name: str = "devopspro"
    environment: str = "local"
    log_level: str = "INFO"
    version: str = "dev"
    git_sha: str = "unknown"


@lru_cache
def get_settings() -> Settings:
    return Settings()
