"""Bearer token authentication and sliding-window rate limiting."""

import hmac
import os
import threading
import time
from collections import defaultdict, deque
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

_bearer_scheme = HTTPBearer(auto_error=False)
_rate_lock = threading.Lock()
_rate_buckets: dict[str, deque[float]] = defaultdict(deque)


def _configured_api_token() -> str:
    token = os.environ.get("API_TOKEN", "").strip()
    if not token or token == "change-me-to-a-long-random-secret":
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Server API_TOKEN is not configured.",
        )
    return token


def _rate_limit_rpm() -> int:
    raw = os.environ.get("RATE_LIMIT_PER_MINUTE", "60").strip()
    try:
        return max(1, int(raw))
    except ValueError:
        return 60


def _client_key(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    if forwarded:
        return forwarded
    return request.client.host if request.client else "unknown"


def verify_auth_and_rate_limit(
    request: Request,
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
) -> str:
    expected = _configured_api_token()
    if (
        credentials is None
        or credentials.scheme.lower() != "bearer"
        or not hmac.compare_digest(credentials.credentials, expected)
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or missing Bearer token.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    limit = _rate_limit_rpm()
    now = time.monotonic()
    cutoff = now - 60.0
    key = _client_key(request)
    with _rate_lock:
        bucket = _rate_buckets[key]
        while bucket and bucket[0] < cutoff:
            bucket.popleft()
        if len(bucket) >= limit:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Rate limit exceeded. Try again shortly.",
                headers={"Retry-After": "60"},
            )
        bucket.append(now)

    return key
