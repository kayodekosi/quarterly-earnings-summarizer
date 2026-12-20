# Build plan

Step 1: Collect PDF URLs. Create a list of quarterly report links; verify they are reachable using a simple HTTP check.
Step 2: Download PDFs. Use Python requests to pull each file; confirm file size matches header.
Step 3: Extract text and tables. Run pdfplumber to get plain text and pandas to read tables; spot‑check a few rows for correctness.
Step 4: Load data into a vector store. Chunk the text, embed with OpenAI embeddings via LangChain, and store in SQLite for fast lookup; run a similarity test on sample queries.
Step 5: Build retrieval‑augmented prompt. Combine retrieved chunks with a clear instruction for the model; test prompt on a known report.
Step 6: Generate summary with LLM. Call OpenAI GPT‑4; verify the output follows the bullet‑point format and stays under 150 words.
Step 7: Validate and publish. Run a keyword checklist (revenue, profit, guidance) and log any missing items; expose the endpoint via FastAPI.

Risks and checks: PDF extraction can miss numbers; verify by comparing extracted totals to the original document. LLM may hallucinate facts; add a post‑process check that required fields appear in the source. Sensitive data could be exposed; enforce HTTPS and keep all files on a secure server.
Success targets: Extraction accuracy above 90% on a sample set. Summaries stay under 150 words and include all required metrics. Positive feedback from at least three finance users after a pilot.
