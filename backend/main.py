"""BFF for the Valify biometrics demo — mints tokens server-side only."""

from __future__ import annotations

import os
import time
from typing import Any

import httpx
from pathlib import Path

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from egy_nid_ocr import post_egy_nid_ocr
from mint_client_assertion import mint_client_assertion
from valify_oauth import oauth_token_form, request_access_token

_BACKEND_DIR = Path(__file__).resolve().parent
load_dotenv(_BACKEND_DIR / ".env")

app = FastAPI(title="Valify Demo BFF", version="1.0.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

_token_cache: dict[str, Any] = {"access_token": None, "expires_at": 0.0, "uses": 0}


def _env(name: str) -> str:
    value = os.getenv(name, "").strip()
    if not value:
        raise HTTPException(500, f"Missing server env: {name}")
    return value


class ClientAssertionBody(BaseModel):
    user_reference_id: str | None = Field(
        default=None,
        description="Optional; returned to the app for VIDV Auth launches",
    )


class EgNidOcrBody(BaseModel):
    front_img: str = Field(description="Base64 JPEG/PNG of NID front (no data-URL prefix)")
    back_img: str = Field(description="Base64 JPEG/PNG of NID back")
    lang: str = "en"
    verify_document: bool = False


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/api/oauth-check")
async def oauth_check() -> dict[str, str | int | bool]:
    """Smoke-test Valify OAuth; returns error name only (no secrets)."""
    import httpx as hx

    try:
        resp = await request_access_token()
    except ValueError as exc:
        return {"ok": False, "stage": "config", "detail": str(exc)}
    except hx.RequestError as exc:
        return {"ok": False, "stage": "network", "detail": str(exc)}
    cid = _env("VIDV_CLIENT_ID")
    csec = _env("VIDV_CLIENT_SECRET")
    meta = {
        "grant_type": oauth_token_form().get("grant_type"),
        "client_id_ends_with": cid[-6:],
        "client_secret_length": len(csec),
        "env_file": str(_BACKEND_DIR / ".env"),
    }
    if resp.status_code == 200:
        return {"ok": True, "http_status": resp.status_code, **meta}
    err = resp.json().get("error") if resp.headers.get("content-type", "").startswith("application/json") else resp.text[:200]
    return {
        "ok": False,
        "http_status": resp.status_code,
        "oauth_error": err,
        **meta,
        "hint": (
            "Biometrics demo uses grant_type=client_credentials (Client ID + Client Secret only), "
            "matching Valify Postman. See VALIFY_OAUTH_GRANT_TYPE in .env.example."
        ),
    }


@app.get("/config/public")
def public_config() -> dict[str, str]:
    """Non-secret values the demo app can read."""
    return {
        "services_base_url": os.getenv("VALIFY_SERVICES_BASE_URL", "https://www.valifystage.com/").rstrip(
            "/"
        )
        + "/",
        "di_base_url": os.getenv("VIDV_DI_BASE_URL", "https://di.valifystage.com"),
        "bundle_key": _env("VIDV_BUNDLE_KEY"),
    }


async def _fetch_oauth_token() -> str:
    """Reuse token per Valify rules: up to 3 calls or 10 minutes."""
    now = time.time()
    cached = _token_cache["access_token"]
    if (
        cached
        and now < _token_cache["expires_at"]
        and _token_cache["uses"] < 3
    ):
        _token_cache["uses"] += 1
        return cached

    resp = await request_access_token()
    if resp.status_code != 200:
        detail = resp.text
        if "unauthorized_client" in detail or "invalid_client" in detail:
            detail = (
                "Valify OAuth rejected the client (invalid_client / unauthorized_client). "
                "Re-copy Client ID and Client Secret from the integration email (no spaces in .env). "
                "Username, Password, Client ID, Client Secret, and Bundle Key must be from the same bundle. "
                "If using placeholder/fake credentials, OAuth will always fail until real staging creds are set."
            )
        raise HTTPException(resp.status_code, detail)
    body = resp.json()
    token = body["access_token"]
    _token_cache.update(
        access_token=token,
        expires_at=now + min(int(body.get("expires_in", 600)), 600) - 5,
        uses=1,
    )
    return token


@app.post("/api/biometrics/access-token")
async def biometrics_access_token() -> dict[str, str]:
    """OAuth access token for the standalone VIDV Biometrics SDK."""
    return {"access_token": await _fetch_oauth_token()}


@app.post("/api/ocr/egy-nid")
async def egy_nid_ocr(body: EgNidOcrBody) -> dict[str, Any]:
    """
    Scan NID front/back, return OCR transaction_id and the same access_token
    for biometrics face-match (use facematch_ocr_transactionId + same token).
    """
    token = await _fetch_oauth_token()
    bundle_key = _env("VIDV_BUNDLE_KEY")
    try:
        ocr_json = await post_egy_nid_ocr(
            access_token=token,
            bundle_key=bundle_key,
            front_img_b64=body.front_img.strip(),
            back_img_b64=body.back_img.strip(),
            lang=body.lang,
            verify_document=body.verify_document,
        )
    except RuntimeError as exc:
        raise HTTPException(502, str(exc)) from exc
    except httpx.RequestError as exc:
        raise HTTPException(502, f"OCR request failed: {exc}") from exc

    tx = ocr_json.get("transaction_id")
    if not tx:
        raise HTTPException(502, f"OCR response missing transaction_id: {str(ocr_json)[:300]}")

    result = ocr_json.get("result") if isinstance(ocr_json.get("result"), dict) else {}
    return {
        "access_token": token,
        "transaction_id": str(tx),
        "trials_remaining": ocr_json.get("trials_remaining"),
        "ocr_preview": {
            "full_name": result.get("full_name"),
            "front_nid": result.get("front_nid"),
        },
    }


@app.post("/api/auth/client-assertion")
def auth_client_assertion(body: ClientAssertionBody | None = None) -> dict[str, str]:
    """HS256 client_assertion for VIDV Auth SDK (native 4.1.x)."""
    assertion = mint_client_assertion(
        client_id=_env("VIDV_CLIENT_ID"),
        client_secret=_env("VIDV_CLIENT_SECRET"),
        di_base_url=os.getenv("VIDV_DI_BASE_URL", "https://di.valifystage.com"),
        bundle_key=_env("VIDV_BUNDLE_KEY"),
    )
    return {
        "client_assertion": assertion,
        "di_base_url": os.getenv("VIDV_DI_BASE_URL", "https://di.valifystage.com"),
        "bundle_key": _env("VIDV_BUNDLE_KEY"),
        "user_reference_id": (body.user_reference_id if body else None) or "demo-user-001",
    }