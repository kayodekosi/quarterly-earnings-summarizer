# Security - Quarterly Earnings Summarizer

- Secrets never live in the repository: `.env` is git-ignored locally and Swarm secrets are used in production.
- `POST /documents` is off unless `DOCS_TOKEN` is set, and then needs that token.
- Prompt-injection patterns and over-long inputs are refused before the model is called; refusals are counted and logged without the raw text.
- With `STRICT_GROUNDING=true` the assistant refuses when nothing relevant was retrieved, instead of guessing.
- The container runs as a non-root user; the database is reachable only on the internal overlay network.

## Risks named in the proposal

- PDF extraction can miss numbers; verify by comparing extracted totals to the original document.,- LLM may hallucinate facts; add a post‑process check that required fields appear in the source.,- Sensitive data could be exposed; enforce HTTPS and keep all files on a secure server.

---
Copyright (c) 2026 Kayode Okosi.
