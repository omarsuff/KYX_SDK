"""Local OAuth diagnostic — prints field shapes and Valify error only (no secrets)."""
from __future__ import annotations

import os
import re

import httpx
from dotenv import load_dotenv

from valify_oauth import oauth_token_form, token_url

load_dotenv()

FIELDS = (
    "VIDV_CLIENT_ID",
    "VIDV_CLIENT_SECRET",
    "VIDV_BUNDLE_KEY",
    "VALIFY_TOKEN_URL",
    "VALIFY_OAUTH_GRANT_TYPE",
)


def _shape(name: str) -> str:
    v = os.getenv(name, "")
    issues = []
    if v != v.strip():
        issues.append("leading/trailing whitespace")
    if re.search(r"\s", v.strip()) and "PASSWORD" not in name:
        issues.append("contains inner whitespace")
    if not v.strip() and name not in ("VALIFY_OAUTH_GRANT_TYPE",):
        issues.append("EMPTY")
    return f"len={len(v)} " + (", ".join(issues) if issues else "ok")


def main() -> None:
    print("=== .env field shapes (no values printed) ===")
    for f in FIELDS:
        print(f"  {f}: {_shape(f)}")

    try:
        data = oauth_token_form()
    except ValueError as e:
        print(f"CONFIG ERROR: {e}")
        return

    url = token_url()
    print(f"\n=== POST {url} ===")
    print(f"grant_type={data.get('grant_type')}")
    try:
        r = httpx.post(url, data=data, timeout=30.0)
    except httpx.RequestError as e:
        print(f"REQUEST ERROR: {e}")
        return
    print(f"HTTP {r.status_code}")
    try:
        body = r.json()
        if r.status_code == 200:
            print("ok: access_token received, expires_in", body.get("expires_in"))
        else:
            print("error:", body.get("error"))
            print("error_description:", body.get("error_description", body))
    except Exception:
        print("body:", r.text[:500])


if __name__ == "__main__":
    main()