"""BFF for the Valify biometrics demo — mints tokens server-side only."""

from __future__ import annotations

import base64
import json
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


def _decode_jwt_payload(assertion: str) -> dict[str, Any]:
    parts = assertion.split(".")
    if len(parts) != 3:
        raise ValueError("Not a JWT")
    padded = parts[1] + "=" * (-len(parts[1]) % 4)
    return json.loads(base64.urlsafe_b64decode(padded).decode("utf-8"))


@app.get("/api/auth/di-smoke")
async def auth_di_smoke() -> dict[str, Any]:
    """POST staging DI /auth/start with a fresh assertion (same shape as the SDK)."""
    di_base = os.getenv("VIDV_DI_BASE_URL", "https://di.valifystage.com").rstrip("/")
    assertion = mint_client_assertion(
        client_id=_env("VIDV_CLIENT_ID"),
        client_secret=_env("VIDV_CLIENT_SECRET"),
        di_base_url=di_base,
        bundle_key=_env("VIDV_BUNDLE_KEY"),
    )
    payload = {
        "client_assertion": assertion,
        "device_id": "bff-smoke-probe",
        "latitude": "30.044420",
        "longitude": "31.235712",
        "user_reference_id": "bff-smoke-user",
    }
    url = f"{di_base}/api/v2/auth/start"
    async with httpx.AsyncClient(timeout=30.0) as client:
        resp = await client.post(url, json=payload)
    body: Any
    if resp.headers.get("content-type", "").startswith("application/json"):
        try:
            body = resp.json()
        except Exception:
            body = resp.text[:500]
    else:
        body = resp.text[:500]

    err = body.get("error") if isinstance(body, dict) else None
    hint = None
    if resp.status_code == 401 and err == "unknown_client":
        hint = (
            "Digital Identity does not recognize this client_id/bundle_key for Auth. "
            "OAuth (biometrics) can work while Auth/DI is still not provisioned. "
            "Ask Valify to enable VIDV Auth on staging for your client_id and bundle_key."
        )
    elif resp.status_code == 503 and err == "identity_lookup_failed":
        hint = (
            "DI could not resolve the user identity on /auth/start. Common causes: "
            "(1) tenant is SSO/federated — you must pass user_assertion or authorization_code "
            "+ code_verifier, not only user_reference_id; "
            "(2) password tenant but Valify has not linked your UFID/phone to an identity yet; "
            "(3) staging identity lookup misconfiguration — ask Valify which auth_mode your bundle uses."
        )
    elif resp.status_code == 422 and err == "missing_identifier":
        hint = (
            "DI requires phone_number, user_reference_id, or a federated credential on /auth/start."
        )

    return {
        "ok": resp.status_code == 200,
        "http_status": resp.status_code,
        "di_url": url,
        "response": body,
        "hint": hint,
    }


@app.get("/api/auth/assertion-preview")
def auth_assertion_preview() -> dict[str, Any]:
    """Decode minted JWT claims (no secret) — verify aud / bundle_key / client id align."""
    di_base = os.getenv("VIDV_DI_BASE_URL", "https://di.valifystage.com").rstrip("/")
    client_id = _env("VIDV_CLIENT_ID")
    assertion = mint_client_assertion(
        client_id=client_id,
        client_secret=_env("VIDV_CLIENT_SECRET"),
        di_base_url=di_base,
        bundle_key=_env("VIDV_BUNDLE_KEY"),
    )
    claims = _decode_jwt_payload(assertion)
    aud = claims.get("aud")
    return {
        "di_base_url": di_base,
        "client_id_ends_with": client_id[-6:],
        "bundle_key_prefix": _env("VIDV_BUNDLE_KEY")[:8] + "…",
        "claims": claims,
        "checks": {
            "aud_matches_di_base_url": aud == di_base,
            "bundle_key_in_claims": claims.get("bundle_key") == _env("VIDV_BUNDLE_KEY"),
            "iss_matches_client_id": claims.get("iss") == client_id,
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
    user_ref = (body.user_reference_id if body else None) or ""
    user_ref = user_ref.strip()
    payload: dict[str, str] = {
        "client_assertion": assertion,
        "di_base_url": os.getenv("VIDV_DI_BASE_URL", "https://di.valifystage.com").rstrip("/"),
        "bundle_key": _env("VIDV_BUNDLE_KEY"),
    }
    if user_ref:
        payload["user_reference_id"] = user_ref
    return payload