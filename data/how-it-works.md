# How it works

Step 1: User requests a summary. The user submits a PDF link and the quarter of interest.
Step 2: System downloads the PDF. The backend fetches the file securely.
Step 3: Text and tables are extracted. PDF parsing tools turn the document into structured data.
Step 4: Relevant sections are retrieved. A vector store finds the parts most related to the request.
Step 5: LLM generates the brief. A prompt guides the model to write a short bullet‑point summary.
Step 6: Summary returned to user. The result is displayed in the chat or emailed as requested.

Tools: Python, LangChain, OpenAI GPT‑4, pdfplumber, pandas, SQLite, FastAPI, Docker, Git.
