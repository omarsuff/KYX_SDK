"""Valify OAuth token request — matches Postman client_credentials flow."""

from __future__ import annotations

import os
from pathlib import Path

import httpx
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent / ".env")


def oauth_token_form() -> dict[str, str]:
    """Build form body for POST /api/o/token/ (server-side only)."""
    grant = (os.getenv("VALIFY_OAUTH_GRANT_TYPE") or "client_credentials").strip()
    client_id = (os.getenv("VIDV_CLIENT_ID") or "").strip()
    client_secret = (os.getenv("VIDV_CLIENT_SECRET") or "").strip()
    if not client_id or not client_secret:
        raise ValueError("VIDV_CLIENT_ID and VIDV_CLIENT_SECRET are required")

    if grant == "client_credentials":
        return {
            "grant_type": "client_credentials",
            "client_id": client_id,
            "client_secret": client_secret,
        }

    if grant == "password":
        username = (os.getenv("VIDV_API_USERNAME") or "").strip()
        password = (os.getenv("VIDV_API_PASSWORD") or "").strip()
        if not username or not password:
            raise ValueError("VIDV_API_USERNAME and VIDV_API_PASSWORD required for password grant")
        return {
            "grant_type": "password",
            "username": username,
            "password": password,
            "client_id": client_id,
            "client_secret": client_secret,
        }

    raise ValueError(f"Unsupported VALIFY_OAUTH_GRANT_TYPE: {grant}")


def token_url() -> str:
    return (os.getenv("VALIFY_TOKEN_URL") or "https://www.valifystage.com/api/o/token/").strip()


async def request_access_token() -> httpx.Response:
    async with httpx.AsyncClient(timeout=30.0) as client:
        return await client.post(token_url(), data=oauth_token_form())