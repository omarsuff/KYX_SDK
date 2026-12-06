"""Mint a VIDV client_assertion (HS256 JWT). Run on your backend only."""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import time
import uuid


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def mint_client_assertion(
    client_id: str,
    client_secret: str,
    di_base_url: str,
    bundle_key: str,
    ttl_seconds: int = 60,
) -> str:
    now = int(time.time())
    header = {"alg": "HS256", "typ": "JWT"}
    claims = {
        "iss": client_id,
        "sub": client_id,
        "aud": di_base_url.rstrip("/"),
        "iat": now,
        "exp": now + ttl_seconds,
        "jti": str(uuid.uuid4()),
        "bundle_key": bundle_key,
    }
    signing_input = (
        _b64url(json.dumps(header, separators=(",", ":")).encode())
        + "."
        + _b64url(json.dumps(claims, separators=(",", ":")).encode())
    )
    signature = hmac.new(
        client_secret.encode(), signing_input.encode(), hashlib.sha256
    ).digest()
    return signing_input + "." + _b64url(signature)