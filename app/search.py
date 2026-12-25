# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Full-text search on OpenSearch or Elasticsearch (for example the free Aiven for OpenSearch service).

Set SEARCH_URL to the service URI, e.g. https://avnadmin:PASSWORD@my-search.aivencloud.com:12345
Without it, every function is a no-op and /search uses the vector store instead.
"""
import logging

import httpx

from .config import env

log = logging.getLogger("search")
INDEX = env("SEARCH_INDEX", "quarterly-earnings-summarizer")


def _url() -> str:
    u = env("SEARCH_URL").strip()
    return "" if u.lower() in ("", "none") else u.rstrip("/")


def backend() -> str:
    return "opensearch" if _url() else "vector-store"


def _client() -> httpx.Client:
    return httpx.Client(base_url=_url(), timeout=10)


def index(doc_id: str, text: str, source: str = "") -> bool:
    if not _url():
        return False
    try:
        with _client() as c:
            r = c.put(f"/{INDEX}/_doc/{doc_id}", json={"text": text, "source": source})
            r.raise_for_status()
        return True
    except Exception as e:  # search is optional: never fail the request because of it
        log.warning("search index failed: %s", e)
        return False


def query(q: str, k: int = 5):
    """Returns a list of hits, or None when no search service is configured (or it is unreachable)."""
    if not _url():
        return None
    try:
        with _client() as c:
            r = c.post(f"/{INDEX}/_search", json={"size": k, "query": {"match": {"text": q}}})
            if r.status_code == 404:  # index not created yet: nothing indexed
                return []
            r.raise_for_status()
            return [{"id": h["_id"], "source": h["_source"].get("source", ""), "score": round(h.get("_score") or 0, 3), "text": h["_source"].get("text", "")[:300]}
                    for h in r.json().get("hits", {}).get("hits", [])]
    except Exception as e:
        log.warning("search query failed: %s", e)
        return None
