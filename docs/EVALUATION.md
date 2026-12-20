# Evaluation - Quarterly Earnings Summarizer

`eval/questions.jsonl` holds questions with the expected behaviour (`answer` or `refuse`). `make eval` runs them against the API and reports the pass rate and latency.

## Success targets from the proposal

- [ ] Extraction accuracy above 90% on a sample set.,- [ ] Summaries stay under 150 words and include all required metrics.,- [ ] Positive feedback from at least three finance users after a pilot.

## Adding cases

Add one JSON object per line: `{"question": "...", "expect": "answer"}` or `{"question": "...", "expect": "refuse"}`. Keep at least 20 cases, including ones the assistant must refuse.

---
Copyright (c) 2026 Kayode Okosi.
