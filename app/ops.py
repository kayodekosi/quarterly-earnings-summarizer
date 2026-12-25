# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Monitoring doorway: Grafana and Prometheus at /ops/grafana/ and /ops/prometheus/ on the app's own public link, only for people the
Agents Hub lets in. The hub signs a 2-minute ticket with OPS_KEY (this project's monitoring key, shared only with the hub) for users with
the right; a valid ticket becomes an 8-hour session cookie. Without OPS_KEY (local runs) these addresses do not exist."""
import hashlib
import hmac
import time

import httpx
from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response, StreamingResponse
from starlette.background import BackgroundTask

from .config import env

router = APIRouter()
UPSTREAM = {"grafana": env("OPS_GRAFANA_URL", "http://grafana:3000"), "prometheus": env("OPS_PROMETHEUS_URL", "http://prometheus:9090")}
COOKIE = "ops_session"
SESSION_SECONDS = 8 * 3600
HOP = {"connection", "keep-alive", "proxy-authenticate", "proxy-authorization", "te", "trailer", "trailers", "transfer-encoding", "upgrade", "host"}
client = httpx.AsyncClient(timeout=httpx.Timeout(60.0, connect=5.0), follow_redirects=False)


def key() -> str:
    k = env("OPS_KEY")
    return k if len(k) >= 32 and k != "none" else ""


def sign(k: str, kind: str, exp: int, user: str) -> str:
    return hmac.new(k.encode(), f"{kind}|{exp}|{user}".encode(), hashlib.sha256).hexdigest()


def check(k: str, token: str, kind: str):
    """The user name in a valid, unexpired ticket or session; otherwise None."""
    try:
        exp_s, uhex, sig = token.split(".")
        exp, user = int(exp_s), bytes.fromhex(uhex).decode()
    except (ValueError, UnicodeDecodeError):
        return None
    now = int(time.time())
    if exp < now or (kind == "ticket" and exp > now + 300) or (kind == "session" and exp > now + SESSION_SECONDS + 60):
        return None
    return user if hmac.compare_digest(sig, sign(k, kind, exp, user)) else None


def denied() -> HTMLResponse:
    return HTMLResponse("<!doctype html><title>Monitoring</title><body style='font-family:system-ui;max-width:560px;margin:3rem auto'>"
                        "<h2>Monitoring is private</h2><p>Open it from the Agents Hub: the project's page, <b>Project code</b>, then the "
                        "<b>Grafana</b> or <b>Prometheus</b> link. Access links last 2 minutes; sessions last 8 hours.</p></body>", status_code=403)


@router.api_route("/ops/{svc}", methods=["GET", "HEAD"], include_in_schema=False)
async def ops_root(svc: str, request: Request):
    return RedirectResponse(f"/ops/{svc}/" + (f"?{request.url.query}" if request.url.query else ""), status_code=307)


@router.api_route("/ops/{svc}/{path:path}", methods=["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"], include_in_schema=False)
async def ops(svc: str, path: str, request: Request):
    k = key()
    if not k or svc not in UPSTREAM:
        return Response(status_code=404)
    ticket = request.query_params.get("ticket")
    if ticket:
        user = check(k, ticket, "ticket")
        if not user:
            return denied()
        exp = int(time.time()) + SESSION_SECONDS
        resp = RedirectResponse(f"/ops/{svc}/", status_code=303)
        resp.set_cookie(COOKIE, f"{exp}.{user.encode().hex()}.{sign(k, 'session', exp, user)}", max_age=SESSION_SECONDS,
                        httponly=True, secure=True, samesite="lax", path="/ops/")
        return resp
    if not check(k, request.cookies.get(COOKIE, ""), "session"):
        return denied()
    # Grafana and Prometheus are served under the same /ops/<name>/ path, so the path passes through unchanged
    url = UPSTREAM[svc] + request.url.path + (f"?{request.url.query}" if request.url.query else "")
    headers = [(n, v) for n, v in request.headers.items() if n.lower() not in HOP]
    host = request.headers.get("host", "")
    headers += [("host", host), ("x-forwarded-host", host), ("x-forwarded-proto", "https")]
    try:
        up = await client.send(client.build_request(request.method, url, headers=headers, content=request.stream()), stream=True)
    except httpx.HTTPError:
        return HTMLResponse(f"<p style='font-family:system-ui'>{svc.title()} is not running yet (it starts a minute after a deploy; "
                            "MONITORING_REPLICAS=0 leaves it out).</p>", status_code=502)
    resp = StreamingResponse(up.aiter_raw(), status_code=up.status_code, background=BackgroundTask(up.aclose))
    resp.raw_headers = [(n.encode("latin-1"), v.encode("latin-1")) for n, v in up.headers.multi_items() if n.lower() not in HOP]
    resp.raw_headers.append((b"referrer-policy", b"same-origin"))
    return resp
