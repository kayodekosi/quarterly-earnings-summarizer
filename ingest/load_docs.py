# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Loads every .md / .txt file in data/ into the API (one passage per paragraph)."""
import argparse
import pathlib

import httpx


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--api", default="http://localhost:8000")
    ap.add_argument("--token", required=True, help="DOCS_TOKEN of the API")
    ap.add_argument("--dir", default=str(pathlib.Path(__file__).resolve().parent.parent / "data"))
    a = ap.parse_args()
    n = 0
    for f in sorted(pathlib.Path(a.dir).glob("*")):
        if f.suffix not in (".md", ".txt"):
            continue
        for i, para in enumerate(p.strip() for p in f.read_text(encoding="utf-8").split("\n\n")):
            if len(para) < 20:
                continue
            r = httpx.post(a.api + "/documents", json={"id": f"{f.stem}-{i}", "text": para, "source": f.name}, headers={"x-docs-token": a.token}, timeout=30)
            r.raise_for_status()
            n += 1
    print(f"loaded {n} passages")


if __name__ == "__main__":
    main()
