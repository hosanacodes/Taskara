from pydantic_settings import BaseSettings
from typing import Optional


class Settings(BaseSettings):
    # App
    APP_NAME: str = "Taskara"
    API_V1_PREFIX: str = "/api/v1"
    DEBUG: bool = False

    # Database
    DATABASE_URL: str

    # JWT
    JWT_SECRET_KEY: str
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 15
    REFRESH_TOKEN_EXPIRE_DAYS: int = 30

    # Google OAuth
    GOOGLE_CLIENT_ID: str
    GOOGLE_CLIENT_SECRET: str = ""

    # Account deletion: days after a deletion in which signing in restores the
    # account. Once they have passed, the account and its data may be purged.
    ACCOUNT_DELETE_GRACE_DAYS: int = 30

    # Hours between two runs of the job that purges expired deleted accounts.
    # The first run is at startup.
    ACCOUNT_PURGE_INTERVAL_HOURS: float = 24

    class Config:
        env_file = ".env"
        case_sensitive = True


settings = Settings()