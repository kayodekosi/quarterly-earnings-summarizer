# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
import time

import httpx
from fastapi.testclient import TestClient

import app.main as main
from app import ops

KEY = "k" * 40


def ticket(user="ana@example.com", exp=None, k=KEY, kind="ticket"):
    exp = exp or int(time.time()) + 120
    return f"{exp}.{user.encode().hex()}.{ops.sign(k, kind, exp, user)}"


def setup(monkeypatch, seen):
    monkeypatch.setenv("OPS_KEY", KEY)

    async def page():
        yield b"grafana page"

    def upstream(req: httpx.Request):                    # stands in for Grafana / Prometheus (a streamed reply, like the real ones)
        seen.append(req)
        return httpx.Response(200, content=page(), headers={"set-cookie": "grafana_session=1; Path=/ops/grafana/"})

    monkeypatch.setattr(ops, "client", httpx.AsyncClient(transport=httpx.MockTransport(upstream)))
    return TestClient(main.app, base_url="https://demo.trycloudflare.com")


def test_ops_off_without_key(monkeypatch):
    monkeypatch.delenv("OPS_KEY", raising=False)
    assert TestClient(main.app).get("/ops/grafana/").status_code == 404


def test_ops_needs_a_hub_ticket(monkeypatch):
    seen = []
    c = setup(monkeypatch, seen)
    assert c.get("/ops/grafana/").status_code == 403                                      # no ticket, no session
    assert c.get("/ops/grafana/?ticket=" + ticket(k="x" * 40)).status_code == 403         # signed with another key
    assert c.get("/ops/grafana/?ticket=" + ticket(exp=int(time.time()) - 5)).status_code == 403   # expired
    assert c.get("/ops/unknown/").status_code == 404
    assert not seen


def test_ticket_gives_a_session_then_pages_pass_through(monkeypatch):
    seen = []
    c = setup(monkeypatch, seen)
    r = c.get("/ops/grafana/?ticket=" + ticket(), follow_redirects=False)
    assert r.status_code == 303 and r.headers["location"] == "/ops/grafana/" and "ops_session=" in r.headers["set-cookie"]
    r = c.get("/ops/grafana/d/app?orgId=1")
    assert r.status_code == 200 and r.text == "grafana page" and "grafana_session=1" in r.headers["set-cookie"]
    assert str(seen[0].url) == "http://grafana:3000/ops/grafana/d/app?orgId=1" and seen[0].headers["host"] == "demo.trycloudflare.com"
    assert c.get("/ops/prometheus/graph").status_code == 200 and str(seen[1].url) == "http://prometheus:9090/ops/prometheus/graph"
