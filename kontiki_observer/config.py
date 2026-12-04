# Observer configuration: journal file, reading cron, prompt, and run deadlines.
#
# Example (all fields):
#
# app:
#   sqlite_path: /var/lib/kontiki-observer/observer.sqlite
#   cron: "0 7 * * *"
#   prompt: /etc/kontiki-observer/prompts/reading.md
#   run_timeout_seconds: 900
#   recover_interval_seconds: 60
from pydantic import BaseModel, ConfigDict, Field


class AppConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    sqlite_path: str = Field(min_length=1)
    cron: str = Field(min_length=1)
    prompt: str = Field(min_length=1)
    run_timeout_seconds: int = Field(gt=0)
    recover_interval_seconds: int = Field(gt=0)


class ServiceConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    app: AppConfig
