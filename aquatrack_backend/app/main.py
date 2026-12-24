import asyncio
import sys
import time
from contextlib import asynccontextmanager

import uvicorn
from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.api.deps import require_cap
from app.api.v1 import api_router
from app.core.config import settings
from app.core.crash_reporting import init_crash_reporting
from app.core.database import init_db
from app.core.monitoring import (
    HealthChecker,
    metrics,
    monitoring_middleware,
    system_monitoring_task,
)
from app.middleware.rate_limiting import rate_limit_middleware
from app.middleware.security_headers import security_headers_middleware
from app.services.email_service import cleanup_expired_tokens_task


def _force_utf8_console() -> None:
    """Stop a log line from being able to kill a request on Windows.

    The default console encoding on Windows is cp1252, which cannot encode the
    emoji this codebase logs freely — achievement names, coach replies, email
    templates, and a `✅ User created` in the register handler. Printing one
    raises UnicodeEncodeError *after* the work is committed, and the `except`
    block that tries to report it prints a traceback containing the same
    character, throwing a second time. The result is a bare 500 for a request
    that actually succeeded (registration, 2026-08-17).

    Linux/Railway defaults to UTF-8 and never hit this, which is why it stayed
    hidden. `errors="replace"` means a console that genuinely cannot render a
    glyph prints "?" instead of taking the request down with it.
    """
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if reconfigure is not None:
            try:
                reconfigure(encoding="utf-8", errors="replace")
            except Exception:
                # Never let logging setup be the thing that stops the app.
                pass


_force_utf8_console()

# Before the app is built, so the framework hooks are in place.
init_crash_reporting()

# Background task references for cleanup
background_tasks = []


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan management"""
    # Startup
    print("Starting Wafubi API...")

    # Initialize database
    init_db()
    print("Database initialized")

    # Start background tasks if monitoring enabled
    if settings.ENABLE_MONITORING:
        # Start system monitoring task
        monitoring_task = asyncio.create_task(system_monitoring_task())
        background_tasks.append(monitoring_task)
        print("System monitoring started")

        # Start email token cleanup task
        cleanup_task = asyncio.create_task(cleanup_expired_tokens_task())
        background_tasks.append(cleanup_task)
        print("Email token cleanup started")

    print("Wafubi API is ready!")

    yield

    # Shutdown
    print("Shutting down Wafubi API...")

    # Cancel background tasks
    for task in background_tasks:
        task.cancel()
        try:
            await task
        except asyncio.CancelledError:
            pass

    print("Wafubi API shutdown complete")


# FastAPI app instance
app = FastAPI(
    title="Wafubi API",
    description="The hydration tracking app backend that feels alive",
    version="1.0.0",
    lifespan=lifespan,
    docs_url="/docs" if settings.ENVIRONMENT == "development" else None,
    redoc_url="/redoc" if settings.ENVIRONMENT == "development" else None,
    openapi_url="/openapi.json" if settings.ENVIRONMENT == "development" else None,
)

# Performance monitoring middleware
if settings.ENABLE_MONITORING:
    app.middleware("http")(monitoring_middleware)

# Rate limiting middleware
if settings.ENABLE_RATE_LIMITING:
    app.middleware("http")(rate_limit_middleware)

# Security response headers. Registered after rate limiting so it wraps it and
# the 429 responses carry the headers too; CORS stays outermost.
app.middleware("http")(security_headers_middleware)

# CORS middleware cho Flutter app
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.ALLOWED_ORIGINS,
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS"],
    allow_headers=[
        "Accept",
        "Accept-Language",
        "Content-Language",
        "Content-Type",
        "Authorization",
        "X-Requested-With",
        "X-RateLimit-Limit",
        "X-RateLimit-Remaining",
        "X-RateLimit-Reset",
    ],
    expose_headers=[
        "X-Process-Time",
        "X-RateLimit-Limit",
        "X-RateLimit-Remaining",
        "X-RateLimit-Reset",
        "X-RateLimit-Window",
    ],
)

# API routes
app.include_router(api_router, prefix="/api/v1")


@app.get("/", response_class=JSONResponse)
async def root():
    """Health check endpoint"""
    return {
        "message": "Wafubi API is running! 💧",
        "version": "1.0.0",
        "status": "healthy",
        "features": "Phase 4 - Production Ready + Smart Scan + Social Features + Achievements",
    }


@app.get("/health", response_class=JSONResponse)
async def health_check():
    """Basic health check"""
    return {
        "status": "ok",
        "environment": settings.ENVIRONMENT,
        "version": "1.0.0",
        "uptime_seconds": int(time.time() - metrics.start_time),
    }


@app.get(
    "/health/detailed",
    response_class=JSONResponse,
    dependencies=[Depends(require_cap("data.view"))],
)
async def detailed_health_check():
    """Comprehensive health check with system metrics"""
    if not settings.ENABLE_MONITORING:
        return {"error": "Monitoring disabled"}

    health_data = await HealthChecker.get_comprehensive_health()
    return health_data


@app.get(
    "/metrics",
    response_class=JSONResponse,
    dependencies=[Depends(require_cap("data.view"))],
)
async def get_metrics():
    """Get application metrics"""
    if not settings.ENABLE_MONITORING:
        return {"error": "Monitoring disabled"}

    return {
        "request_stats": metrics.get_request_stats(),
        "system_stats": metrics.get_system_stats(),
        "recent_errors": metrics.get_recent_errors(10),
    }


if __name__ == "__main__":
    uvicorn.run(
        "app.main:app",
        host="0.0.0.0",
        port=8001,
        reload=settings.ENVIRONMENT == "development",
    )
