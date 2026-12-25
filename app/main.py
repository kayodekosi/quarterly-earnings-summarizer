# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Quarterly Earnings Summarizer - API service (proposed project, starter code)."""
import json
import logging
import re
import time
import uuid
from pathlib import Path

from fastapi import FastAPI, Header, HTTPException
from fastapi.responses import FileResponse
from prometheus_client import Counter, Histogram, make_asgi_app
from pydantic import BaseModel, Field

from .config import env, flag
from .guardrails import Refusal, check_input, check_output, redact
from .llm import LLMClient
from . import events, ops, search
from .retrieval import make_store

log = logging.getLogger("app")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

ROOT = Path(__file__).resolve().parent
SYSTEM_PROMPT = (ROOT / "prompt.txt").read_text(encoding="utf-8")
STRICT = flag("STRICT_GROUNDING", True)

app = FastAPI(title="Quarterly Earnings Summarizer", version="0.1.0", description="Turn raw earnings PDFs into short executive briefs.\n\n© 2026 Kayode Okosi · MIT License",
              docs_url=None, license_info={"name": "MIT"})   # /docs: the styled page below (web/docs.html)
app.mount("/metrics", make_asgi_app())
app.include_router(ops.router)   # /ops/grafana/, /ops/prometheus/: only with a ticket from the Agents Hub (app/ops.py)
REQUESTS = Counter("app_requests_total", "Requests by endpoint and outcome", ["endpoint", "outcome"])
LATENCY = Histogram("app_request_seconds", "Request latency in seconds", ["endpoint"])
REFUSALS = Counter("app_refusals_total", "Guardrail refusals by reason", ["reason"])

store = make_store(env("DATABASE_URL"))
_llm = None


def get_llm():
    global _llm
    if _llm is None and env("LLM_BASE_URL"):
        _llm = LLMClient(env("LLM_BASE_URL"), env("LLM_API_KEY"), env("LLM_MODEL", "gpt-4o-mini"))
    return _llm


class AskIn(BaseModel):
    question: str = Field(min_length=1, max_length=8000)
    top_k: int = Field(default=4, ge=1, le=10)


class DocIn(BaseModel):
    id: str = Field(min_length=1, max_length=200)
    text: str = Field(min_length=1, max_length=20000)
    source: str = ""


@app.get("/health")
def health():
    return {"status": "ok", "documents": store.count(), "llm": bool(env("LLM_BASE_URL")), "search": search.backend(), "events": events.backend()}


def unpack(reply: str):
    """The prompt may ask the model for JSON {answer, chart, safety_notes}. Accept that (also inside a ```json block) or plain text,
    and return (answer text, chart or None, safety notes or None) so the page shows words, not raw JSON."""
    text = (reply or "").strip()
    fenced = re.match(r"^```(?:json)?\s*(.*?)\s*```$", text, re.S)
    if fenced:
        text = fenced.group(1).strip()
    if text.startswith("{"):
        try:
            data = json.loads(text)
        except ValueError:
            return reply, None, None
        if isinstance(data, dict) and isinstance(data.get("answer"), str):
            notes = next((data[k] for k in ("safety_notes", "safety_note", "safety") if data.get(k)), None)
            if isinstance(notes, list):
                notes = " ".join(str(n) for n in notes)
            return data["answer"], data.get("chart") or None, (str(notes) if notes else None)
    return reply, None, None


@app.post("/ask")
def ask(body: AskIn):
    t0, rid = time.perf_counter(), uuid.uuid4().hex[:8]
    try:
        question = check_input(body.question)
        passages = store.search(question, body.top_k)
        sources = [{"id": p.id, "source": p.source, "score": round(p.score, 3)} for p in passages]
        context = "\n\n".join(f"[{i + 1}] {p.text}" for i, p in enumerate(passages)) or "(no relevant passages found)"
        llm = get_llm()
        if llm is None:
            answer = "The language model is not configured (set LLM_BASE_URL). Most relevant passages:\n" + context
        else:
            if STRICT and not passages:
                raise Refusal("ungrounded", "I don't have enough information in my sources to answer that reliably.")
            answer = llm.chat(SYSTEM_PROMPT, f"Context:\n{context}\n\nQuestion: {question}\n\nAnswer using only the context and cite passages like [1].")
        answer, chart, notes = unpack(answer)
        answer = check_output(answer, sources, STRICT and llm is not None)
        REQUESTS.labels("ask", "ok").inc()
        log.info("ask rid=%s ok sources=%d", rid, len(sources))
        return {"answer": answer, "chart": chart, "safety_notes": notes, "sources": sources, "refused": False, "request_id": rid}
    except Refusal as r:
        REQUESTS.labels("ask", "refused").inc()
        REFUSALS.labels(r.reason).inc()
        log.info("ask rid=%s refused reason=%s q=%s", rid, r.reason, redact(body.question)[:80])
        return {"answer": r.message, "sources": [], "refused": True, "reason": r.reason, "request_id": rid}
    except Exception:
        REQUESTS.labels("ask", "error").inc()
        log.exception("ask rid=%s failed", rid)
        raise HTTPException(status_code=502, detail="The model call failed. Try again shortly.")
    finally:
        LATENCY.labels("ask").observe(time.perf_counter() - t0)


def seed_if_empty() -> int:
    """The first start with no documents loads the project's own sample documents (data/, one passage per paragraph,
    like ingest/load_docs.py), so a new live site can answer straight away. AUTO_SEED=0 turns this off."""
    if env("AUTO_SEED", "1") == "0":
        return 0
    try:
        if store.count():
            return 0
        n = 0
        for f in sorted((ROOT.parent / "data").glob("*")):
            if f.suffix not in (".md", ".txt"):
                continue
            for i, para in enumerate(p.strip() for p in f.read_text(encoding="utf-8").split("\n\n")):
                if len(para) < 20:
                    continue
                store.add(f"{f.stem}-{i}", para, f.name)
                search.index(f"{f.stem}-{i}", para, f.name)
                n += 1
        log.info("loaded %d sample passages from data/ (the store was empty)", n)
        return n
    except Exception as e:                      # never stops the app from starting
        log.warning("could not load the sample documents: %s", e)
        return 0


@app.on_event("startup")
def _seed() -> None:
    seed_if_empty()


@app.post("/documents")
def add_document(doc: DocIn, x_docs_token: str = Header(default="")):
    token = env("DOCS_TOKEN")
    if not token or x_docs_token != token:
        raise HTTPException(status_code=403, detail="Adding documents needs the DOCS_TOKEN.")
    store.add(doc.id, doc.text, doc.source)
    search.index(doc.id, doc.text, doc.source)                       # OpenSearch (Aiven) when SEARCH_URL is set
    events.publish("document.added", {"id": doc.id, "source": doc.source})  # Valkey stream when STREAM_URL is set
    REQUESTS.labels("documents", "ok").inc()
    return {"ok": True, "documents": store.count()}


@app.get("/search")
def keyword_search(q: str, k: int = 5):
    """Keyword search: OpenSearch when SEARCH_URL is set, otherwise the vector store."""
    q = check_input(q) if q.strip() else ""
    if not q:
        raise HTTPException(status_code=400, detail="Type something to search for.")
    hits = search.query(q, min(max(k, 1), 20))
    if hits is None:
        hits = [{"id": p.id, "source": p.source, "score": round(p.score, 3), "text": p.text[:300]} for p in store.search(q, k)]
    REQUESTS.labels("search", "ok").inc()
    return {"backend": search.backend(), "results": hits}


@app.get("/", include_in_schema=False)
def home():
    return FileResponse(ROOT.parent / "web" / "index.html")


@app.get("/docs", include_in_schema=False)
def docs():
    """The API reference: Swagger UI in the project's own design (web/docs.html), reading /openapi.json."""
    return FileResponse(ROOT.parent / "web" / "docs.html")
