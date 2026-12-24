from typing import List

from pydantic import model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings from environment variables"""

    # App Settings
    PROJECT_NAME: str = "Wafubi API"
    VERSION: str = "1.0.0"
    ENVIRONMENT: str = "development"

    # CORS Settings
    ALLOWED_ORIGINS: List[str] = [
        "http://localhost:3000",  # Flutter web debug
        "http://127.0.0.1:3000",
        "http://localhost:3001",  # Flutter web NEW PORT
        "http://127.0.0.1:3001",
        "http://localhost:3002",  # Flutter web PORT 3002
        "http://127.0.0.1:3002",
        "http://localhost:5173",  # Admin Console (Vite dev server)
        "http://127.0.0.1:5173",
        "http://localhost:4173",  # Admin Console (Vite preview build)
        "http://127.0.0.1:4173",
        "http://localhost:8080",  # Flutter web
        "http://127.0.0.1:8080",
        "http://localhost:64038",  # Flutter app current port
        "http://127.0.0.1:64038",
        "capacitor://localhost",  # Capacitor mobile app
        "ionic://localhost",  # Ionic mobile app
        "http://localhost",  # Mobile dev
        "*",  # Development only - remove for production
    ]

    # Database Settings
    # Managed hosts (Railway, Render, …) inject a single DATABASE_URL — prefer it.
    # The DB_* parts below stay as a fallback for hand-rolled Postgres setups.
    DATABASE_URL: str = ""
    DB_HOST: str = "localhost"
    DB_PORT: int = 5432
    DB_USER: str = "aquatrack_user"
    DB_PASSWORD: str = "aquatrack_password"
    DB_NAME: str = "aquatrack_db"

    @property
    def database_url(self) -> str:
        """Resolve the SQLAlchemy URL.

        Priority: explicit DATABASE_URL (managed Postgres) > SQLite in
        development > DB_* parts assembled into a Postgres URL.
        """
        if self.DATABASE_URL:
            # Railway/Heroku style "postgres://" is rejected by SQLAlchemy 2.x —
            # normalise to the "postgresql://" driver scheme it expects.
            if self.DATABASE_URL.startswith("postgres://"):
                return self.DATABASE_URL.replace("postgres://", "postgresql://", 1)
            return self.DATABASE_URL
        if self.ENVIRONMENT == "development":
            return "sqlite:///./aquatrack_water_formula.db"
        return (
            f"postgresql://{self.DB_USER}:{self.DB_PASSWORD}"
            f"@{self.DB_HOST}:{self.DB_PORT}/{self.DB_NAME}"
        )

    # Security Settings
    SECRET_KEY: str = "your-super-secret-key-change-this-in-production"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 30
    REFRESH_TOKEN_EXPIRE_DAYS: int = 30

    # AI Settings
    OPENAI_API_KEY: str = ""
    ANTHROPIC_API_KEY: str = ""

    # Google Sign-In (ADR 0006): the OAuth *Web* client ID — the audience the
    # google_sign_in plugin puts in its ID tokens (serverClientId).
    GOOGLE_CLIENT_ID: str = ""

    # Smart Scan Vision Settings (ADR-0005)
    # Model is env-configurable so a retired model is a config change, not a deploy
    # Eval 2026-06-11 (n=10): Sonnet ~= Haiku accuracy at 3x cost -> Haiku.
    # 1568px: clear-water fill detection needs all the resolution it can get.
    VISION_MODEL: str = "claude-haiku-4-5"
    VISION_MAX_IMAGE_DIMENSION: int = 1568

    # AI Coach model (env-configurable like VISION_MODEL). Shares ANTHROPIC_API_KEY
    # with Vision; a retired model is then a config change, not a redeploy.
    COACH_MODEL: str = "claude-haiku-4-5"

    # Stats insights model — the Haiku tier (cheap, fast); reuse the exact id
    # proven to work here (coach/vision) rather than 3.x snapshots that this
    # key/SDK failed to call. Low-stakes + heavily cached. Env-configurable.
    INSIGHTS_MODEL: str = "claude-haiku-4-5"

    # Email Settings.
    # Cloud hosts (Railway, Render...) block outbound SMTP ports (25/465/587),
    # so production sends via Brevo's HTTPS API when BREVO_API_KEY is set; SMTP
    # stays as the local-dev transport. FROM_EMAIL must be a verified Brevo sender.
    BREVO_API_KEY: str = ""
    SMTP_HOST: str = "smtp.gmail.com"
    SMTP_PORT: int = 587
    SMTP_USERNAME: str = ""
    SMTP_PASSWORD: str = ""
    SMTP_USE_TLS: bool = True
    FROM_EMAIL: str = "noreply@wafubi.app"
    FROM_NAME: str = "Wafubi"

    # Frontend URLs
    FRONTEND_URL: str = "http://localhost:3000"  # Flutter web or mobile deep link base
    APP_STORE_URL: str = "https://play.google.com/store/apps/details?id=com.wafubi.app"

    # Security Settings (Production)
    # Left unset, this follows ENVIRONMENT: off in development (so repeated
    # login testing does not lock you out), on everywhere else. Setting the env
    # var explicitly always wins. It used to default to False unconditionally,
    # which meant production shipped with no rate limiting at all — the app
    # calls Claude on three separate features, so that was an uncapped bill as
    # much as it was a brute-force hole.
    ENABLE_RATE_LIMITING: bool = False
    BCRYPT_ROUNDS: int = 12
    SESSION_COOKIE_SECURE: bool = False  # Set True in production with HTTPS
    SESSION_COOKIE_HTTPONLY: bool = True
    REQUIRE_EMAIL_VERIFICATION: bool = True

    # File Upload Settings
    MAX_FILE_SIZE_MB: int = 10
    ALLOWED_FILE_TYPES: List[str] = ["image/jpeg", "image/png", "image/webp"]
    UPLOAD_DIRECTORY: str = "./uploads"

    # Object storage (Cloudflare R2) — persistent scan-image storage.
    # The container disk is ephemeral; training images must outlive redeploys.
    # When these are unset (local dev), images fall back to UPLOAD_DIRECTORY.
    R2_ACCOUNT_ID: str = ""
    R2_ACCESS_KEY_ID: str = ""
    R2_SECRET_ACCESS_KEY: str = ""
    R2_BUCKET: str = ""
    R2_ENDPOINT_URL: str = ""  # optional; derived from account id when empty

    @property
    def r2_endpoint(self) -> str:
        """R2 S3 API endpoint (explicit override, else derived from account id)."""
        if self.R2_ENDPOINT_URL:
            return self.R2_ENDPOINT_URL
        return f"https://{self.R2_ACCOUNT_ID}.r2.cloudflarestorage.com"

    @property
    def r2_enabled(self) -> bool:
        """True only when R2 credentials and bucket are fully configured."""
        return bool(
            self.R2_ACCESS_KEY_ID
            and self.R2_SECRET_ACCESS_KEY
            and self.R2_BUCKET
            and (self.R2_ENDPOINT_URL or self.R2_ACCOUNT_ID)
        )

    # Rate Limiting Settings
    RATE_LIMIT_REQUESTS_PER_MINUTE: int = 60
    RATE_LIMIT_BURST: int = 100

    # App specific settings
    DEFAULT_DAILY_GOAL_ML: int = 2000
    MAX_DAILY_GOAL_ML: int = 5000
    MIN_DAILY_GOAL_ML: int = 1000

    # Level system settings
    BASE_XP_PER_LEVEL: int = 100
    XP_MULTIPLIER: float = 1.5
    MAX_LEVEL: int = 50

    # Monitoring Settings
    ENABLE_MONITORING: bool = True
    HEALTH_CHECK_INTERVAL_SECONDS: int = 60
    LOG_LEVEL: str = "INFO"

    # Crash reporting (Sentry). Empty means off, so development stays quiet.
    SENTRY_DSN: str = ""
    SENTRY_RELEASE: str = ""  # e.g. a commit hash; optional

    model_config = SettingsConfigDict(
        env_file=".env", env_file_encoding="utf-8", case_sensitive=True
    )

    @model_validator(mode="after")
    def _derive_environment_defaults(self) -> "Settings":
        """Turn on rate limiting outside development unless told otherwise.

        `model_fields_set` only contains fields that were actually supplied (by
        env var or .env), so an explicit ENABLE_RATE_LIMITING=false still wins.
        """
        if "ENABLE_RATE_LIMITING" not in self.model_fields_set:
            self.ENABLE_RATE_LIMITING = self.ENVIRONMENT != "development"
        return self


# Global settings instance
settings = Settings()
