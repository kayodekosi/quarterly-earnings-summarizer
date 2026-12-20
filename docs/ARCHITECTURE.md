# Architecture - Quarterly Earnings Summarizer

## Components

```mermaid
flowchart LR
  U(["User / client"]) --> A["app: FastAPI API + web UI"]
  A --> G["Guardrails"]
  A --> DB[("PostgreSQL + pgvector")]
  A --> L["LLM endpoint (OpenAI-compatible)"]
  P["Prometheus"] -- scrapes /metrics --> A
  GR["Grafana"] --> P
```

- **app** (FastAPI): `/ask`, `/documents`, `/health`, `/metrics` and the web UI. Stateless, so Swarm can run several replicas.
- **Guardrails** (`app/guardrails.py`): input length and prompt-injection checks before the model; grounding and empty-answer checks after it.
- **Retriever** (`app/retrieval.py`): stores passages with a 256-dimension embedding in PostgreSQL + pgvector (or in memory for tests). The built-in hashing embedder needs no external service; swap in a real embedding model for production quality.
- **LLM client** (`app/llm.py`): any OpenAI-compatible chat endpoint.
- **Monitoring**: Prometheus scrapes `/metrics`; Grafana ships with a dashboard for request rate, latency and refusals.

## Request flow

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

## Request sequence

```mermaid
sequenceDiagram
  participant U as User
  participant A as API
  participant G as Guardrails
  participant R as Retriever (pgvector)
  participant L as LLM
  U->>A: POST /ask {question}
  A->>G: check_input()
  alt unsafe or out of scope
    G-->>A: refuse
    A-->>U: refusal (logged)
  else allowed
    A->>R: search(question, k)
    R-->>A: top-k passages
    A->>L: system prompt + passages + question
    L-->>A: draft answer
    A->>G: check_output()
    A-->>U: answer + sources
  end
```

---
Copyright (c) 2026 Kayode Okosi.
