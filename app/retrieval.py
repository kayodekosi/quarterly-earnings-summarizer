# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Stores passages with a small embedding and returns the most similar ones.
PostgreSQL + pgvector when DATABASE_URL is set, otherwise an in-memory store (tests and quick demos).
The hashing embedder needs no external service; replace embed() with a real embedding model for production quality."""
import hashlib
import math
import re
from dataclasses import dataclass

DIM = 256
WORD = re.compile(r"[a-z0-9]+")


def embed(text: str) -> list:
    vec = [0.0] * DIM
    for tok in WORD.findall((text or "").lower()):
        h = int(hashlib.sha1(tok.encode()).hexdigest(), 16)
        vec[h % DIM] += 1.0 if (h >> 8) % 2 == 0 else -1.0
    norm = math.sqrt(sum(v * v for v in vec)) or 1.0
    return [v / norm for v in vec]


def cosine(a: list, b: list) -> float:
    return sum(x * y for x, y in zip(a, b))


@dataclass
class Passage:
    id: str
    text: str
    source: str = ""
    score: float = 0.0


class MemoryStore:
    def __init__(self):
        self.rows = {}

    def add(self, pid: str, text: str, source: str = "") -> None:
        self.rows[pid] = (text, source, embed(text))

    def search(self, query: str, k: int = 4, min_score: float = 0.05) -> list:
        q = embed(query)
        scored = [Passage(pid, t, s, cosine(q, e)) for pid, (t, s, e) in self.rows.items()]
        return [p for p in sorted(scored, key=lambda p: p.score, reverse=True)[:k] if p.score >= min_score]

    def count(self) -> int:
        return len(self.rows)


class PgStore:
    def __init__(self, url: str):
        import psycopg  # imported here so tests run without a database driver connection

        self.conn = psycopg.connect(url, autocommit=True)

    @staticmethod
    def _vec(v: list) -> str:
        return "[" + ",".join(f"{x:.6f}" for x in v) + "]"

    def add(self, pid: str, text: str, source: str = "") -> None:
        self.conn.execute(
            "INSERT INTO documents (id, text, source, embedding) VALUES (%s, %s, %s, %s::vector) "
            "ON CONFLICT (id) DO UPDATE SET text = EXCLUDED.text, source = EXCLUDED.source, embedding = EXCLUDED.embedding",
            (pid, text, source, self._vec(embed(text))),
        )

    def search(self, query: str, k: int = 4, min_score: float = 0.05) -> list:
        rows = self.conn.execute(
            "SELECT id, text, source, 1 - (embedding <=> %s::vector) AS score FROM documents ORDER BY embedding <=> %s::vector LIMIT %s",
            (self._vec(embed(query)), self._vec(embed(query)), k),
        ).fetchall()
        return [Passage(r[0], r[1], r[2], float(r[3])) for r in rows if float(r[3]) >= min_score]

    def count(self) -> int:
        return self.conn.execute("SELECT count(*) FROM documents").fetchone()[0]


def make_store(url: str):
    return PgStore(url) if url else MemoryStore()
