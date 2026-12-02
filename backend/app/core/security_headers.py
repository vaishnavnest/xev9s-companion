import os

from fastapi import FastAPI, Request, Response
from fastapi.middleware.cors import CORSMiddleware


async def add_security_headers(request: Request, call_next) -> Response:
    """Attach baseline HTTP security headers to all API responses."""
    response = await call_next(request)
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("Cache-Control", "no-store")
    response.headers.setdefault("Cross-Origin-Resource-Policy", "same-origin")
    return response


def configure_security_middleware(app: FastAPI) -> None:
    """Register CORS and baseline security headers on the FastAPI app."""
    cors_raw = os.getenv("CORS_ORIGINS", "http://localhost:8080,http://127.0.0.1:8080")
    app.add_middleware(
        CORSMiddleware,
        allow_origins=[o.strip() for o in cors_raw.split(",") if o.strip()],
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
        expose_headers=["Content-Disposition"],
    )
    app.middleware("http")(add_security_headers)
