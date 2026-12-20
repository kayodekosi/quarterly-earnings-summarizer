# Build plan - Quarterly Earnings Summarizer

Tick each step when its check passes.

## 1. Collect PDF URLs,,Create a list of quarterly report links; verify they are reachable using a simple HTTP check.,,- [ ] Done,- [ ] Check passed,
## 2. Download PDFs,,Use Python requests to pull each file; confirm file size matches header.,,- [ ] Done,- [ ] Check passed,
## 3. Extract text and tables,,Run pdfplumber to get plain text and pandas to read tables; spot‑check a few rows for correctness.,,- [ ] Done,- [ ] Check passed,
## 4. Load data into a vector store,,Chunk the text, embed with OpenAI embeddings via LangChain, and store in SQLite for fast lookup; run a similarity test on sample queries.,,- [ ] Done,- [ ] Check passed,
## 5. Build retrieval‑augmented prompt,,Combine retrieved chunks with a clear instruction for the model; test prompt on a known report.,,- [ ] Done,- [ ] Check passed,
## 6. Generate summary with LLM,,Call OpenAI GPT‑4; verify the output follows the bullet‑point format and stays under 150 words.,,- [ ] Done,- [ ] Check passed,
## 7. Validate and publish,,Run a keyword checklist (revenue, profit, guidance) and log any missing items; expose the endpoint via FastAPI.,,- [ ] Done,- [ ] Check passed,
---
Copyright (c) 2026 Kayode Okosi.
