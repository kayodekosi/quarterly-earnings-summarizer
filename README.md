# Quarterly Earnings Summarizer

> Turn raw earnings PDFs into short executive briefs.

**Status: proposed project - starter code.** This repository is the foundation of a planned project. The service already runs end to end, but it is an early version: it is not a finished product and claims no users or results.

**Start here: [docs/GUIDE.md](docs/GUIDE.md)** - a step-by-step guide with pictures: run it on your PC, change it, put it online, open its links and monitoring.

## What it does

The project reads quarterly earnings PDFs, pulls out tables and narrative text, and creates a concise summary for finance leaders. It helps analysts save time and focus on decision making. The output is a bullet‑point brief that highlights revenue, profit, and key trends. The system runs automatically each quarter.

**Problem.** Financial analysts spend hours copying data from PDFs and writing summaries. The process is slow and prone to errors.

**Solution.** An automated pipeline extracts the data and lets a language model write a clear executive summary. The result is consistent, fast, and easy to review.

**Who it is for.** Finance analysts, investors, and senior managers who need quick insights from earnings reports.

## How a request flows

```mermaid
flowchart TD
  S0["1. User requests a summary"]
  S0 --> S1
  S1["2. System downloads the PDF"]
  S1 --> S2
  S2["3. Text and tables are extracted"]
  S2 --> S3
  S3["4. Relevant sections are retrieved"]
  S3 --> S4
  S4["5. LLM generates the brief"]
  S4 --> S5
  S5["6. Summary returned to user"]
```

1. **User requests a summary** - The user submits a PDF link and the quarter of interest.
2. **System downloads the PDF** - The backend fetches the file securely.
3. **Text and tables are extracted** - PDF parsing tools turn the document into structured data.
4. **Relevant sections are retrieved** - A vector store finds the parts most related to the request.
5. **LLM generates the brief** - A prompt guides the model to write a short bullet‑point summary.
6. **Summary returned to user** - The result is displayed in the chat or emailed as requested.

## Architecture

```mermaid
flowchart LR
  U(["User / client"]) --> A["app: FastAPI API + web UI"]
  A --> G["Guardrails"]
  A --> DB[("PostgreSQL + pgvector")]
  A --> L["LLM endpoint (OpenAI-compatible)"]
  P["Prometheus"] -- scrapes /metrics --> A
  GR["Grafana"] --> P
```

More detail, including the request sequence: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Quick start (local, Docker Compose)

```bash
cp .env.example .env        # set LLM_BASE_URL, LLM_API_KEY and LLM_MODEL
make up                     # or: docker compose up -d --build
make seed                   # load the sample documents
curl -s localhost:8000/health
curl -s -X POST localhost:8000/ask -H 'content-type: application/json' -d '{"question": "Explain Quarterly Earnings Summarizer in simple words"}'
```

- Web UI: http://localhost:8000  ·  API docs: http://localhost:8000/docs
- Prometheus: http://localhost:9090  ·  Grafana: http://localhost:3000 (admin / the GRAFANA_PASSWORD in .env)

With no LLM configured the API still runs: `/ask` returns the retrieved passages and says the model is not set up.

## Production (Docker Swarm)

```bash
docker swarm init                       # once, on the manager node
export LLM_API_KEY=... POSTGRES_PASSWORD=... GRAFANA_PASSWORD=...
./scripts/deploy-swarm.sh              # creates the secrets and runs: docker stack deploy -c docker-stack.yml quarterly-earnings-summarizer
```

The stack runs 2 API replicas with rolling, start-first updates, keeps passwords in Swarm secrets, and pins the database to a node labelled `db=true`. See [docs/OPERATIONS.md](docs/OPERATIONS.md).

## Free deployment (Docker Swarm + Cloudflare Tunnel)

Run the stack on a free server (Azure free services with Azure PostgreSQL, Oracle Cloud Always Free, or your own laptop) and publish it through a free Cloudflare Tunnel: create the Azure resources with `scripts/azure-create.sh` (or set up any Ubuntu server with `scripts/setup-free-vm.sh`), add the secrets, then run **Actions > deploy**. Step by step: [docs/DEPLOY_FREE.md](docs/DEPLOY_FREE.md).

## Repository layout

```
app/                FastAPI service (API, guardrails, retrieval, search, events, LLM client, metrics)
worker/             event consumer (Valkey stream, consumer group)
app/prompt.txt      system prompt of the assistant
web/index.html      small chat UI served at /
db/init.sql         pgvector schema
ingest/             loads documents into the store
data/               sample documents
eval/               evaluation questions and runner
tests/              unit tests (pytest)
monitoring/         Prometheus config, Grafana datasource and dashboard
docker-compose.yml  local stack
docker-stack.yml    Docker Swarm stack
deploy/             Cloudflare Tunnel stack files (named or quick link)
scripts/            deploy-swarm.sh, azure-create.sh, setup-free-vm.sh, tunnel-url.sh, report-link.sh
.github/workflows/  ci (tests, image for Intel + ARM) and deploy (to your swarm over SSH)
docs/               architecture, build plan, operations, security, evaluation
```

## Build plan

- [ ] **1. Collect PDF URLs** - Create a list of quarterly report links; verify they are reachable using a simple HTTP check.
- [ ] **2. Download PDFs** - Use Python requests to pull each file; confirm file size matches header.
- [ ] **3. Extract text and tables** - Run pdfplumber to get plain text and pandas to read tables; spot‑check a few rows for correctness.
- [ ] **4. Load data into a vector store** - Chunk the text, embed with OpenAI embeddings via LangChain, and store in SQLite for fast lookup; run a similarity test on sample queries.
- [ ] **5. Build retrieval‑augmented prompt** - Combine retrieved chunks with a clear instruction for the model; test prompt on a known report.
- [ ] **6. Generate summary with LLM** - Call OpenAI GPT‑4; verify the output follows the bullet‑point format and stays under 150 words.
- [ ] **7. Validate and publish** - Run a keyword checklist (revenue, profit, guidance) and log any missing items; expose the endpoint via FastAPI.

## Planned tools

Python · LangChain · OpenAI GPT‑4 · pdfplumber · pandas · SQLite · FastAPI · Docker · Git

## Risks and checks

- PDF extraction can miss numbers; verify by comparing extracted totals to the original document.,- LLM may hallucinate facts; add a post‑process check that required fields appear in the source.,- Sensitive data could be exposed; enforce HTTPS and keep all files on a secure server.

## Success targets

- Extraction accuracy above 90% on a sample set.,- Summaries stay under 150 words and include all required metrics.,- Positive feedback from at least three finance users after a pilot.

## Try asking

- Explain Quarterly Earnings Summarizer in simple words,- How would Quarterly Earnings Summarizer work for the organisation, step by step?,- Which tools would you use to build Quarterly Earnings Summarizer, and why?,- How would you test that Quarterly Earnings Summarizer works well?

## Configuration

| Variable | Purpose | Default |
|---|---|---|
| `LLM_BASE_URL` | OpenAI-compatible endpoint (vLLM, OpenRouter, OpenAI, Azure OpenAI...) | empty = no LLM |
| `LLM_MODEL` | model name | `gpt-4o-mini` |
| `LLM_API_KEY` | API key (in Swarm: the `llm_api_key` secret) | empty |
| `DATABASE_URL` | PostgreSQL with pgvector | in-memory store if empty |
| `STRICT_GROUNDING` | refuse when nothing relevant is retrieved | `true` |
| `DOCS_TOKEN` | token for `POST /documents` | empty = endpoint off |
| `SEARCH_URL` | OpenSearch / Elasticsearch URI (e.g. Aiven for OpenSearch) for `/search` | empty = vector store |
| `STREAM_URL` | Valkey / Redis URI (e.g. Aiven for Valkey) for events, read by `worker/` | empty = events off |

## Copyright

Copyright (c) 2026 Kayode Okosi. Released under the MIT License (see LICENSE).
