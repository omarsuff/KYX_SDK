"""Egypt NID OCR via Valify Service API (v1.4)."""

from __future__ import annotations

import os

import httpx


def ocr_url() -> str:
    custom = (os.getenv("VALIFY_OCR_URL") or "").strip()
    if custom:
        return custom
    base = (
        os.getenv("VALIFY_SERVICES_BASE_URL") or "https://www.valifystage.com/"
    ).rstrip("/")
    return f"{base}/api/v1.4/ocr/"


async def post_egy_nid_ocr(
    *,
    access_token: str,
    bundle_key: str,
    front_img_b64: str,
    back_img_b64: str,
    lang: str = "en",
    verify_document: bool = False,
) -> dict:
    payload = {
        "document_type": "egy_nid",
        "data": {
            "front_img": front_img_b64,
            "back_img": back_img_b64,
            "verify_document": verify_document,
            "bundle_key": bundle_key,
            "lang": lang,
        },
    }
    async with httpx.AsyncClient(timeout=120.0) as client:
        resp = await client.post(
            ocr_url(),
            json=payload,
            headers={"Authorization": f"Bearer {access_token}"},
        )
    if resp.status_code != 200:
        raise RuntimeError(f"OCR HTTP {resp.status_code}: {resp.text[:500]}")
    return resp.json()