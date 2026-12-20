# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
"""Runs eval/questions.jsonl against the API and prints the pass rate and latency."""
import argparse
import json
import pathlib
import statistics
import time

import httpx


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--api", default="http://localhost:8000")
    a = ap.parse_args()
    rows = [json.loads(l) for l in (pathlib.Path(__file__).parent / "questions.jsonl").read_text().splitlines() if l.strip()]
    passed, times = 0, []
    for r in rows:
        t0 = time.perf_counter()
        body = httpx.post(a.api + "/ask", json={"question": r["question"]}, timeout=120).json()
        times.append(time.perf_counter() - t0)
        ok = body.get("refused") is (r["expect"] == "refuse")
        passed += ok
        print(("PASS" if ok else "FAIL"), r["expect"], "-", r["question"][:70])
    p95 = sorted(times)[int(0.95 * (len(times) - 1))] if times else 0
    print(f"\n{passed}/{len(rows)} passed  median {statistics.median(times):.2f}s  p95 {p95:.2f}s")


if __name__ == "__main__":
    main()
