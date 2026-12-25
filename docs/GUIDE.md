# Project guide - Quarterly Earnings Summarizer

Everything about this project in one place: what it is, how to run it on your PC, how to change it, how it goes online, and how to see its links and monitoring. Each part has a picture first, then the steps.

**Contents**
1. [The big picture](#1-the-big-picture)
2. [How work flows](#2-how-work-flows)
3. [What is in the folder](#3-what-is-in-the-folder)
4. [Get the code into VS Code](#4-get-the-code-into-vs-code)
5. [Your settings (.env)](#5-your-settings-env)
6. [Run it on your PC](#6-run-it-on-your-pc)
7. [Make a change and check it](#7-make-a-change-and-check-it)
8. [Send your change live](#8-send-your-change-live)
9. [Put it online from the Agents Hub](#9-put-it-online-from-the-agents-hub)
10. [Load documents into the live site](#10-load-documents-into-the-live-site)
11. [Links and monitoring (private)](#11-links-and-monitoring-private)
12. [Copyright and licence](#12-copyright-and-licence)
13. [Who can do what](#13-who-can-do-what)
14. [If something goes wrong](#14-if-something-goes-wrong)
15. [Words used in this guide](#15-words-used-in-this-guide)

---

## 1. The big picture

When someone opens the project's link, this is what answers them:

```mermaid
flowchart LR
  V(["Visitor"]) -->|"opens the link"| CF["Cloudflare link<br/>https://...trycloudflare.com"]
  CF --> APP["App<br/>web page + API"]
  APP -->|"asks"| AI["AI model<br/>OpenRouter"]
  APP --> DB[("Database<br/>Azure PostgreSQL")]
  APP --> OS[("Search<br/>Aiven OpenSearch")]
  APP --> EV[["Events<br/>Aiven Valkey"]]
  PR["Prometheus<br/>collects numbers"] -->|"reads /metrics"| APP
  GF["Grafana<br/>shows graphs"] --> PR
  subgraph SRV["Your Azure server - Docker Swarm"]
    APP
    PR
    GF
  end
```

- The **app** answers questions **only from the documents it has been given**, and lists its sources.
- The **AI model** writes the answer; **OpenRouter** provides it, so the server needs no graphics card.
- The **database** keeps the documents; **OpenSearch** and **Valkey** are free services from Aiven.
- **Prometheus** and **Grafana** watch the app. They are private: see [section 11](#11-links-and-monitoring-private).

## 2. How work flows

```mermaid
flowchart LR
  PC["Your PC<br/>VS Code: edit and test"] -->|"Commit + Sync"| GH["GitHub<br/>the code"]
  GH -->|"ci: tests + build<br/>about 10 min"| IMG["App image"]
  IMG -->|"deploy<br/>about 3 min"| SRV["Azure server"]
  SRV --> LIVE(["Live link"])
  GH -->|"git pull"| PC
```

You change the code on your PC, send it to GitHub, and GitHub tests it, builds it and puts it on the server by itself. The live link shows the new version about 15 minutes later.

## 3. What is in the folder

| Folder or file | What it is | You change it? |
|---|---|---|
| `app/` | The app (Python, FastAPI). `main.py` = the web addresses (`/ask`, `/search`, `/health`), `retrieval.py` = finds passages, `llm.py` = talks to the AI, `prompt.txt` = the AI's instructions, `ops.py` = the private door to monitoring | **Yes, most of your work** |
| `web/index.html` | The page visitors see | Yes |
| `data/` | Documents the app answers from | Yes, add your own |
| `tests/` | Automatic checks | Yes, with each new feature |
| `docs/BUILD_PLAN.md` | The steps to finish the project | Read it first |
| `worker/` | Reads the event stream | Later |
| `.env.example` | Template of your settings | Copy it ([section 5](#5-your-settings-env)) |
| `docker-compose.yml`, `docker-stack.yml`, `Dockerfile` | How it runs in Docker on your PC and on the server | Rarely |
| `.github/workflows/` | GitHub's automatic test, build and deploy | No |
| `scripts/`, `deploy/`, `monitoring/` | Server set-up, Cloudflare link, Prometheus and Grafana | No |
| `docs/DEPLOY_FREE.md` | Full hosting reference (Azure, Aiven, Cloudflare) | When needed |

## 4. Get the code into VS Code

**Once:** install **VS Code** with the extensions **WSL** and **Python** (both by Microsoft). On Windows, open the **Ubuntu (WSL)** terminal from the Start menu and run:

```bash
sudo apt update && sudo apt install -y git python3-venv python3-pip unzip
```

**Copy the project from GitHub to your PC:**

```bash
mkdir -p ~/projects && cd ~/projects
git clone https://github.com/kayodekosi/quarterly-earnings-summarizer.git
cd quarterly-earnings-summarizer
code .
```

- `git clone` copies the project and keeps its link to GitHub; `code .` opens it in VS Code (bottom-left shows **WSL: Ubuntu**). Answer **Yes, I trust the authors**.
- Already cloned before? Just bring it up to date: `cd ~/projects/quarterly-earnings-summarizer && git pull && code .`

> **Use the clone, not a downloaded zip.** A zip from the hub's **Download zip** is fine for looking around, but it has no link to GitHub, so **Sync Changes** cannot send anything and its server image name may still say `your-github-user`.

## 5. Your settings (.env)

In VS Code open a terminal (**Terminal > New Terminal**; it starts in the project folder) and copy the template:

```bash
cp .env.example .env
```

Open `.env` and set these lines (the template's defaults are for Docker and a graphics-card server):

| Line | Set it to | Why |
|---|---|---|
| `LLM_BASE_URL=` | `https://openrouter.ai/api/v1` | the AI service |
| `LLM_MODEL=` | `openai/gpt-4o-mini` | any model name from openrouter.ai/models |
| `LLM_API_KEY=` | your OpenRouter key (`sk-or-...`) | so the AI answers |
| `DATABASE_URL=` | *(leave empty)* | documents are then kept in memory: no database needed on your PC |
| `DOCS_TOKEN=` | a random value: run `openssl rand -hex 16` | the password for adding documents |

Save with **Ctrl+S**. `.env` stays on your PC: it is never uploaded to GitHub.

## 6. Run it on your PC

```mermaid
flowchart LR
  T1["Terminal 1<br/>start the app"] --> APP["App on your PC<br/>http://localhost:8000"]
  T2["Terminal 2<br/>load the documents"] -->|"7 passages"| APP
  B["Your browser"] -->|"ask a question"| APP
```

**Once - the project's own Python box:**

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

Then press **Ctrl+Shift+P**, choose **Python: Select Interpreter** and pick the one with **.venv**.

**Terminal 1 - start the app** (leave it running; **Ctrl+C** stops it):

```bash
source .venv/bin/activate
set -a; source .env; set +a; uvicorn app.main:app --reload --port 8000
```

**Terminal 2 - load the documents** (click **+** in the terminal panel):

```bash
source .venv/bin/activate
set -a; source .env; set +a
python ingest/load_docs.py --api http://localhost:8000 --token "$DOCS_TOKEN"
```

It says **loaded 7 passages**. Open **http://localhost:8000**, ask a question, and try every feature on **http://localhost:8000/docs**.

- The documents live in memory on your PC: **load them again after each restart** (saving a file restarts the app).
- Port 8000 already used by something else (`/health` shows just "OK")? Use `--port 8001` in both terminals and open http://localhost:8001.
- Full stack like the server (database, Grafana): with Docker Desktop, run `make up`, `make seed`, `make down`.

## 7. Make a change and check it

1. Open a file - try `web/index.html` and change a heading.
2. Save (**Ctrl+S**). The app restarts by itself.
3. Load the documents again (Terminal 2), refresh the page (**Ctrl+F5**).
4. Run the automatic checks:

```bash
python -m pytest -q
```

"passed" = all good; "failed" names the check and line. For real features, follow `docs/BUILD_PLAN.md` one step at a time.

## 8. Send your change live

**Once:** tell Git who you are:

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

**Every time:**

1. Click the **Source Control** icon on the left (**Ctrl+Shift+G**) - it lists your changed files.
2. Type a short message, e.g. `Change the heading`.
3. **Commit** (answer **Yes** to "stage all changes").
4. **Sync Changes**. The first time it asks you to sign in to GitHub - allow it.

From the terminal instead: `git add -A && git commit -m "Change the heading" && git push` (username = your GitHub user, password = your `ghp_` token).

Then watch **GitHub > Actions**: **ci** (green ✓, about 10 minutes), then **deploy** (about 3 minutes). Run **`git pull` before you start work each day.**

> Once you change the code yourself, do **not** press **Push to GitHub** / **Push & deploy** for this project in the Agents Hub again: the hub would write its starter files over yours. Your history is kept, but untangling it is fiddly.

## 9. Put it online from the Agents Hub

```mermaid
flowchart LR
  A["Project code<br/>Push & deploy"] --> B["1. Pushed<br/>code + every secret"]
  B --> C["2. Building<br/>tests + app image"]
  C --> D["3. Deploying<br/>Azure server"]
  D --> E(["4. Live<br/>link + Links row"])
```

1. On the project's page in the hub, click **Project code** (or the private button **Deploy it free**).
2. **2. GitHub repository:** keep the name, choose **Private** or **Public** (asked every time - an existing repository is switched to your choice), tick or untick the copyright ([section 12](#12-copyright-and-licence)), paste a GitHub token (classic token with **repo** and **workflow**; used once, never stored).
3. **3. Host it:** keep **Deploy it free after pushing** ticked (superadmin only).
4. Click **Push & deploy** and watch the four steps. About 15 minutes later the link and the **Links** row appear.

The one-time set-up of Azure, Aiven and the hub's **Control room > deploy settings** is in `docs/DEPLOY_FREE.md`. Unticked, the same button only pushes the code.

### Room on the server: pause, resume, monitoring

The free server has about 1 GB of memory, enough for 2-3 projects running at once (monitoring adds about 300 MB per project). You can host as many as you like and keep only the ones you are showing running:

```mermaid
flowchart LR
  B["Hub: Pause / Resume<br/>Monitoring on / off"] -->|"saved as the wish"| H["Agents Hub"]
  S["Server reporter<br/>every 2 minutes"] -->|"memory + state"| H
  H -->|"the wish"| S
  S -->|"scales only this<br/>project's services"| P(["Project paused<br/>or running"])
```

- **Control room > hosting** lists every hosted project with its state and memory, and a bar of how full the server is. **Project code > Host it** shows the same for one project.
- **Pause** frees all of the project's memory and keeps the code, documents and settings. **Resume** starts it again (a temporary Cloudflare link then changes; the hub shows the new one).
- **Monitoring on / off** switches this project's Grafana and Prometheus (about 300 MB).
- Before a deploy, the panel warns when the server is nearly full and offers to pause another project first.
- The server carries out each button at its next check-in, within 2 minutes. A deploy while the project is paused leaves it paused.

## 10. Load documents into the live site

On its first start, the live site loads the project's sample documents from `data/` by itself (the status pill then shows how many passages it has), and keeps them in the database. Use these steps to add **your own** documents (set the repository variable `AUTO_SEED` to `0` if you want it to start empty).

```mermaid
flowchart LR
  T["1. Make a token<br/>openssl rand -hex 16"] --> S["2. GitHub secret<br/>DOCS_TOKEN"]
  S --> R["3. Actions > deploy<br/>Run workflow"]
  R --> L["4. Load from your PC"]
  L --> Q(["5. Ask on the live site"])
```

1. Run `openssl rand -hex 16` and copy the result.
2. GitHub > your repository > **Settings > Secrets and variables > Actions** > pencil next to **DOCS_TOKEN** > paste > **Update secret**.
3. **Actions** tab (top of the page) > **deploy** > **Run workflow** > **Run workflow**; wait for the green ✓.
4. On your PC, in the project folder with `.venv` active:

```bash
python ingest/load_docs.py --api https://YOUR-LIVE-LINK --token PASTE-THE-TOKEN
```

5. It says **loaded 7 passages**: ask your question on the live link.

Keep the token in a password manager and never paste it into a chat.

## 11. Links and monitoring (private)

When the project is live, the hub shows a **Links** row under **Project code**:

| Link | What it opens | Who |
|---|---|---|
| **App** | the live page | everyone with the link |
| **API docs** | `/docs` - try every feature | everyone with the link |
| **Health check** | `/health` - documents loaded, AI and services connected | everyone with the link |
| **🔒 Grafana** | dashboards: requests, speed, refusals, errors | only people with the right |
| **🔒 Prometheus** | the raw numbers and targets | only people with the right |
| **GitHub** / **Build & deploy runs** | the code and its Actions | as your repository allows |

How the private links keep everyone else out:

```mermaid
sequenceDiagram
  actor You
  participant Hub as Agents Hub
  participant App as App - /ops/
  participant Mon as Grafana or Prometheus
  You->>Hub: click the Grafana link
  Hub->>Hub: does this person have the right?
  alt no right
    Hub-->>You: refused
  else allowed
    Hub-->>You: a pass that works for 2 minutes
    You->>App: open /ops/grafana/ with the pass
    App->>App: is the pass genuine and fresh?
    App-->>You: signed in here for 8 hours
    You->>App: dashboard pages
    App->>Mon: passes them on
    Mon-->>You: Grafana
  end
```

- Each project has its own **monitoring key** (GitHub secret `OPS_KEY`, kept encrypted in the hub). The hub signs each pass with it; the app checks it.
- Grafana and Prometheus have **no public port and no link of their own**. Anyone opening `/ops/...` directly sees "Monitoring is private".
- **Grafana** opens on the dashboard *Quarterly Earnings Summarizer - service* (view only). To change dashboards: **Sign in** with user `admin` and the Grafana password from the hub's deploy settings.
- **Prometheus**: **Status > Targets** shows the app as **UP**; type `app_requests_total` and click **Execute**.
- Each opening is written to the hub's audit log.
- Free memory on the small server: repository variable `MONITORING_REPLICAS` = `0`, then run deploy.

## 12. Copyright and licence

The copyright notice is **optional**. You choose in **Project code > 2. GitHub repository** each time you push:

```mermaid
flowchart TD
  Q{"Add a copyright notice?"} -->|"ticked"| N["Copyright line in every file<br/>+ name of the holder"]
  N --> L{"Licence"}
  L -->|"MIT"| M["Others may reuse the code<br/>if they keep your copyright"]
  L -->|"Proprietary"| P["All rights reserved<br/>viewing only"]
  Q -->|"unticked"| X["No copyright lines<br/>no LICENSE file"]
```

**This repository:** Copyright (c) 2026 Kayode Okosi. Released under the **MIT License** (see `LICENSE`).

To change it later: edit `LICENSE` and the first line of the files (VS Code: **Ctrl+Shift+H** to replace in all files), or push again from the hub with another choice (only if you have not changed the code yourself - see [section 8](#8-send-your-change-live)).

## 13. Who can do what

| Action | Superadmin | User with "Proposed projects > Push to GitHub" on this project | Everyone else |
|---|---|---|---|
| Preview files, download zip | ✓ | ✓ | - |
| Push to GitHub | ✓ | ✓ | - |
| Deploy it free (uses the shared hosting settings) | ✓ | - | - |
| See the Links row, open 🔒 Grafana and 🔒 Prometheus | ✓ | ✓ | - |
| Open the live app, API docs, health check | ✓ | ✓ | ✓ (anyone with the link) |
| Change deploy settings | ✓ | - | - |

Rights are given in the hub's **Control room > users**, limited to the projects you choose.

## 14. If something goes wrong

| You see | Meaning | Fix |
|---|---|---|
| `No such file or directory: .venv/bin/activate` or `.env` | Wrong folder, or set-up not done there | `cd ~/projects/quarterly-earnings-summarizer`, then [section 5](#5-your-settings-env) and [6](#6-run-it-on-your-pc) |
| `Command 'python' not found` | The `.venv` box is not active | `source .venv/bin/activate` |
| `externally-managed-environment` | Installing outside `.venv` | `source .venv/bin/activate` first |
| `Name or service not known` when starting | `.env` still points at Docker or vLLM | Set the lines in [section 5](#5-your-settings-env) |
| `Address already in use` / `/health` shows just "OK" | Another program uses port 8000 | Use `--port 8001` |
| `403 Forbidden` when loading documents | The app and the loader have different `DOCS_TOKEN`s | Start the app with `set -a; source .env; set +a; uvicorn ...` and load again |
| "I don't have enough information in my sources" | The question is not covered by the documents (the status pill shows how many passages there are) | Ask about the project, or add documents ([section 6](#6-run-it-on-your-pc) or [10](#10-load-documents-into-the-live-site)) |
| "The model call failed" / live page "Request failed." | The AI address or key is wrong | `LLM_BASE_URL`, `LLM_MODEL`, `LLM_API_KEY` in `.env`; on the server: GitHub secrets, then run deploy |
| Source Control says "no Git repository" | You opened a downloaded zip | Open the clone ([section 4](#4-get-the-code-into-vs-code)) |
| Push rejected ("fetch first") | GitHub has newer changes | `git pull`, then Sync again |
| Red ✗ in GitHub Actions | A check or the build failed | Open the run > the red step > read the last lines |
| 🔒 link: "Monitoring is private" | The 2-minute pass expired or the address was opened directly | Click the 🔒 link in the hub again |
| `UNPROTECTED PRIVATE KEY FILE` (ssh) | The key file is readable by others | `chmod 600 ~/.ssh/<key-file>` |

## 15. Words used in this guide

| Word | Meaning |
|---|---|
| **Repository** | The project's folder on GitHub, with its full history |
| **Clone** | Your copy of the repository, still linked to GitHub |
| **Commit** | A saved step in the history, with a short message |
| **Push / Sync** | Send your commits to GitHub (`git pull` brings GitHub's to you) |
| **Actions** | GitHub's robots: **ci** tests and builds, **deploy** puts it on the server |
| **Secret** | A setting GitHub keeps hidden (keys, passwords); nobody can read it back |
| **Token** | A password for one purpose (GitHub `ghp_...`, `DOCS_TOKEN`) |
| **venv (`.venv`)** | The project's own box of Python packages |
| **Port** | A numbered door on a computer (8000 = the app on your PC) |
| **Docker Swarm** | Runs the app and its helpers on the server, restarting them if they stop |
| **Cloudflare link** | The public https address of the live site (a temporary one may change after a restart) |

---
Copyright (c) 2026 Kayode Okosi.
