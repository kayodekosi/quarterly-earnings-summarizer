# Free deployment - Quarterly Earnings Summarizer

The short, illustrated version is in [GUIDE.md](GUIDE.md); this page is the full hosting reference.

This puts the Docker Swarm stack on the internet for free: the containers run on a free server (Azure free services, Oracle Cloud or your own laptop), the database can be a managed Azure PostgreSQL, and Cloudflare (free account) gives it a public HTTPS link without opening any port.

```mermaid
flowchart LR
  V(["Visitor"]) -- HTTPS --> CF["Cloudflare (free)"]
  CF -- tunnel --> T["cloudflared service"]
  subgraph S["Free server: one-node Docker Swarm"]
    T --> A["app x2"]
    A --> D[("PostgreSQL + pgvector")]
    P["Prometheus"] --> A
    G["Grafana"] --> P
  end
  GH["GitHub Actions: deploy"] -- SSH --> S
```

## Where it can run for free

| Option | Cost | Good for | Notes |
|---|---|---|---|
| **Azure free services** (B2ats v2 VM + Azure Database for PostgreSQL B1ms) | free within the monthly free amounts | a link that stays up, with a managed database | The free VMs have about 1 GB of memory, so the database moves to Azure PostgreSQL and the stack runs in small-server mode (one API replica, optional extras off). `scripts/azure-create.sh` creates both. |
| **Oracle Cloud Always Free** (Ampere A1 VM, Ubuntu) | free | a bigger free server |  Up to 4 ARM cores and 24 GB memory in the free tier. The CI builds ARM and Intel images, so it runs there. Needs a card to sign up. |
| **Your own laptop (WSL + Docker)** | free | demos, interviews | Online only while the laptop is on. Same steps, run on the laptop. |
| **Play with Docker** (labs.play-with-docker.com) | free | trying Swarm | Sessions end after 4 hours. |
| Cloudflare Containers | $5/month Workers Paid plan | - | Not Docker Swarm, and not on the free plan. **The free Cloudflare plan cannot run these containers**; here it provides the tunnel, the link, HTTPS and protection. |

## One-click deploy from the Agents Hub (recommended)

On the project's page in the hub, open **Project code** (or the superadmin's private button **Deploy it free (Azure + Aiven + Cloudflare)**, which opens the same panel). The panel has three parts: **1. Files** (Preview files, Download zip), **2. GitHub repository** (name, private or public, licence, token) and **3. Host it**. With **Deploy it free after pushing** ticked (superadmin only), **Push & deploy** does everything; unticked, the button only pushes the code:

1. Creates (or updates) this GitHub repository with the Docker Swarm stack, the Cloudflare Tunnel files, the deploy scripts and these docs.
2. Fills in every GitHub secret from the hub's **Control room > deploy settings**: `SWARM_HOST`, `SWARM_USER`, `SWARM_SSH_KEY`, `DATABASE_ADMIN_URL` and this project's own `EXTERNAL_DATABASE_URL`, `LLM_API_KEY`, `GRAFANA_PASSWORD`, `SEARCH_URL`, `STREAM_URL`, a fresh `DOCS_TOKEN` and `HUB_DEPLOY_TOKEN`; and the variables `SMALL_SERVER` and `AUTO_DEPLOY`.
3. GitHub runs **ci**: tests, then the app image for Intel and Arm (about 10 minutes).
4. When ci passes, **deploy** starts by itself (because `AUTO_DEPLOY` = `true`): it copies the stack to the server, creates this project's database on the shared PostgreSQL server, starts the services and the Cloudflare tunnel (about 3 minutes).
5. The server reports its public link to the hub, which shows it under the hub's **Project code** button, and re-checks it every 5 minutes.

The panel follows each stage (pushed, building, deploying, live) and, if a stage fails, says which one and why. Every later push deploys again by itself. To stop automatic deploys, delete the `AUTO_DEPLOY` variable (Settings > Secrets and variables > Actions > Variables).

### One-time setup (shared by every project)

| Once | Where | What |
|---|---|---|
| Azure VM + Docker Swarm | Azure Cloud Shell: `scripts/azure-create.sh`, then `scripts/setup-free-vm.sh` on the VM | One free VM runs every hosted project, each as its own stack |
| Azure Database for PostgreSQL | created by `azure-create.sh` (B1ms, pgvector allowed) | Each project gets its own database on it, created by its first deploy |
| Aiven OpenSearch + Valkey (free plans) | console.aiven.io > Create service | Search (replaces Elasticsearch) and events (replace Kafka); each project uses its own index and stream |
| OpenRouter key | openrouter.ai > Keys | AI answers (replaces vLLM) |
| Deploy settings | hub > Control room > deploy settings | Enter the values above once; they are stored encrypted |
| GitHub token | github.com > Settings > Developer settings > Tokens (classic): `repo` + `workflow` | Typed in the panel for each push, never stored |

### What is running

| Service | Where | Notes |
|---|---|---|
| `quarterly-earnings-summarizer_app` | Docker Swarm on the VM | `/health`, `/docs`, `/search` |
| `quarterly-earnings-summarizer_worker` | Docker Swarm on the VM | only with `STREAM_URL`: reads the Valkey event stream |
| `quarterly-earnings-summarizer_prometheus`, `_grafana` | Docker Swarm on the VM | metrics and dashboards (`MONITORING_REPLICAS` = `0` to leave out) |
| `quarterly-earnings-summarizer_tunnel` | Docker Swarm on the VM | the public HTTPS link through Cloudflare |
| database `quarterly_earnings_summarizer` | Azure PostgreSQL | pgvector table created on the first deploy |

### Links and monitoring (private)

When the project is live, the hub shows a **Links** row under its **Project code** button and in the panel: **App**, **API docs** (`/docs`), **Health check** (`/health`), **🔒 Grafana**, **🔒 Prometheus**, **GitHub** and **Build & deploy runs**.

- **Who can open Grafana and Prometheus:** only the superadmin and users with the right "Proposed projects > Push to GitHub" on this project. The links appear only to them, and each opening is written to the hub's audit log.
- **How it works:** Push & deploy gives the project a monitoring key (GitHub secret `OPS_KEY`, kept in the hub encrypted). Clicking a 🔒 link asks the hub, which checks the person's right and signs a ticket that works for 2 minutes. The app (`app/ops.py`) checks the ticket, then keeps that person signed in to `/ops/grafana/` and `/ops/prometheus/` for 8 hours. Anyone else who tries those addresses gets "Monitoring is private".
- **No open ports:** Grafana and Prometheus have no public port and no link of their own; they are reached only through the app's public link and that check. Azure's firewall still lets in SSH only.
- **Grafana:** opens on the dashboards (view only). The dashboard *Quarterly Earnings Summarizer - service* shows requests per second, latency, refusals and errors. To change dashboards, use **Sign in** with user `admin` and the Grafana password from the hub's deploy settings.
- **Prometheus:** **Status > Targets** shows the app as **UP**; try the query `app_requests_total`. It keeps 7 days of data.
- **Turn them off** (saves memory on the free server): repository variable `MONITORING_REPLICAS` = `0`, then run deploy. The 🔒 links then show "not running".
- **New monitoring key:** Push & deploy again; the old links stop working once the new deploy finishes.

### Checks and fixes

| You see | Meaning | Fix |
|---|---|---|
| 🔒 Grafana or Prometheus: "Monitoring is private" | The 2-minute access link expired, or the address was opened directly | Click the 🔒 link again in the hub |
| 🔒 link: "needs a fresh Push & deploy" | The project was deployed before monitoring links existed | Push & deploy once more (adds `OPS_KEY`) |
| Panel: "Missing in Control room > deploy settings" | A shared value is not saved | Fill it in once in the Control room |
| Panel stops at "Building" with "tests failed" or "image failed" | ci failed | GitHub > Actions > ci > the red step |
| "Deploy failed while connecting to the server" | Wrong `SWARM_HOST` or SSH key | Correct them in deploy settings, Push & deploy again |
| "Could not create the database" | Database link or firewall | In deploy settings, write symbols in the password in code (@ as %40); the server must allow the VM's IP |
| Live, but the link does not open | The temporary link changed | Wait 5 minutes (the hub refreshes it), or use a named tunnel for a fixed link |
| `/health` shows `search: vector-store` | `SEARCH_URL` missing | Add the Aiven OpenSearch Service URI in deploy settings |

## Manual deploy (reference)

The steps the one-click deploy performs, for doing them by hand or on another server.

## Azure (free services)

1. **Repository.** Push it from the hub (Project code > Push to GitHub); the ci workflow publishes the image.
2. **Create the resources.** Open Azure Cloud Shell (the `>_` icon in the portal), upload `scripts/azure-create.sh` and run `DB_PASSWORD='Long-Random-Pass-123' bash azure-create.sh uksouth`. For your first project it creates the shared VM and PostgreSQL server (with pgvector allowed); for later projects it reuses them and only adds a database. It prints every value you need. If the VM size is not offered in that region, try another region or `VM_SIZE=Standard_B2pts_v2` (ARM, also in the free list).
3. **Set up the VM (first project only).** `ssh azureuser@<ip>`, upload `scripts/setup-free-vm.sh`, run `bash setup-free-vm.sh` twice. It also adds swap, which a 1 GB VM needs.
4. **Search and events (optional, free on Aiven).** At console.aiven.io create (once, shared by all projects) a free **OpenSearch** service and a free **Valkey** service. Copy each one's *Service URI* from its Overview page: OpenSearch looks like `https://avnadmin:…@….aivencloud.com:12345`, Valkey like `rediss://default:…@….aivencloud.com:12345`. Each project uses its own index (`quarterly-earnings-summarizer`) and stream (`quarterly-earnings-summarizer:events`), so they never mix.
5. **GitHub.** Secrets: `SWARM_HOST`, `SWARM_USER` (`azureuser`), `SWARM_SSH_KEY`, `EXTERNAL_DATABASE_URL` (printed by the script), `LLM_API_KEY`, `GRAFANA_PASSWORD`, `DOCS_TOKEN` (any long random text: it lets `make seed` add documents), and if you made them `SEARCH_URL` and `STREAM_URL`. Variable: `SMALL_SERVER` = `1`. With `SEARCH_URL` set no Elasticsearch container runs; with `STREAM_URL` set no Kafka container runs and a small `worker` service reads the stream instead.
6. **Deploy.** Actions > deploy > Run workflow. The database table is created on the first run, and the run summary shows the public Cloudflare link.
6b. **Live link in the hub.** After each deploy the server reports its public link to the Agents Hub, and re-checks it every 5 minutes, so the current link shows under the hub's **Project code** button. Pushing from the hub sets this up (it adds the `HUB_DEPLOY_TOKEN` secret). For a fixed link, add the secret `PUBLIC_URL` (e.g. `https://quarterly-earnings-summarizer.your-domain.com`) next to `CLOUDFLARE_TUNNEL_TOKEN`.
7. **Check.** Open `<link>/health`: it lists `search` (`opensearch` or `vector-store`) and `events` (`valkey-stream` or `off`). Add a document (`make seed`, or `POST /documents`), then try `<link>/search?q=…`. On the VM: `docker service logs quarterly-earnings-summarizer_worker` shows each event the worker handled.
8. **Watch the cost.** Keep to one VM of each free size and the one B1ms server; check Cost Management in the portal.

### Where each tool of this project runs

| Tool | Where | On the free Azure setup |
|---|---|---|
| Python | inside the app container on the free VM | yes |
| LangChain | inside the app container on the free VM | yes |
| OpenAI GPT‑4 | an LLM API (OpenRouter or similar, paid per use) | yes, through LLM_BASE_URL |
| pdfplumber | inside the app, or add it as a service | check its memory use |
| pandas | inside the app container on the free VM | yes |
| SQLite | inside the app, or add it as a service | check its memory use |
| FastAPI | inside the app container on the free VM | yes |
| Docker | inside the app container on the free VM | yes |
| Git | inside the app, or add it as a service | check its memory use |
| public link | Cloudflare Tunnel (free) | yes |

### Several projects on one server

Only the projects you deploy are hosted: nothing runs until you press **Run workflow** in a repository (or set its AUTO_DEPLOY variable). Every project you deploy becomes its own stack on the same swarm, with its own networks, volumes, secrets (`<project>_...`), database and Cloudflare link, so they never mix. A 1 GB VM holds about two projects in small-server mode; for a third, leave out the extra monitoring with the repository variable `MONITORING_REPLICAS` = `0`, or stop one: `docker stack rm <project>`. See what runs: `docker stack ls`.

### When the free period ends, or moving to another Azure account

- **What ends:** the free VM hours and the free PostgreSQL B1ms are monthly amounts of the free services, and the PostgreSQL one lasts 12 months. Anything still running after its free amount or period is billed at pay-as-you-go rates. A free account that is not upgraded is disabled after its trial, and its resources stop. Check *Cost Management* and set a budget alert so nothing surprises you.
- **Nothing is lost:** the code, the stack and the deploy workflow live in GitHub. Only the database content lives in Azure.
- **Move:** 1) back up each database: `docker run --rm pgvector/pgvector:pg16 pg_dump "$OLD_URL" > quarterly-earnings-summarizer.sql`; 2) in the new account run `azure-create.sh` again; 3) restore: `docker run --rm -i pgvector/pgvector:pg16 psql "$NEW_URL" < quarterly-earnings-summarizer.sql` (or just re-run `make seed`, which reloads the sample documents); 4) update the `SWARM_HOST`, `SWARM_SSH_KEY` and `EXTERNAL_DATABASE_URL` secrets; 5) run the deploy workflow. A named Cloudflare tunnel keeps the same link; a quick tunnel gets a new one. 6) Delete the old resources: `az group delete -n free-swarm-rg`.

## Other servers (Oracle Cloud, your laptop)

1. **Repository.** Push it from the hub (Project code > Push to GitHub). The ci workflow tests it and publishes the image to GitHub Packages (`ghcr.io/kayodekosi/quarterly-earnings-summarizer`).
2. **Server.** Create an Oracle Cloud Always Free VM: shape *VM.Standard.A1.Flex* (2 cores, 12 GB is plenty), image *Ubuntu 24.04*, and save the SSH key it offers. Keep only SSH open: the tunnel needs no open ports.
3. **Set it up.** Connect (`ssh -i key.pem ubuntu@<server-ip>`), copy `scripts/setup-free-vm.sh` there and run `bash setup-free-vm.sh` twice (the first run installs Docker).
4. **Secrets.** On GitHub: Settings > Secrets and variables > Actions > New repository secret. Add `SWARM_HOST` (server IP), `SWARM_USER` (`ubuntu`), `SWARM_SSH_KEY` (the whole private key file), `LLM_API_KEY`, `POSTGRES_PASSWORD`, `GRAFANA_PASSWORD`.
5. **Deploy.** Actions > deploy > Run workflow. The run summary shows the public link.
6. **Fixed link (optional).** With a domain on your free Cloudflare account: Zero Trust > Networks > Tunnels > Create a tunnel (Cloudflared), copy the token into the `CLOUDFLARE_TUNNEL_TOKEN` secret, and add a public hostname (for example `quarterly-earnings-summarizer.your-domain.com`) pointing to `http://app:8000`. Run the workflow again. Without a domain you get a quick-tunnel link (`https://<words>.trycloudflare.com`) that changes on restart.
7. **Check.** Open the link, `/health` and `/docs`. On the server: `docker stack services quarterly-earnings-summarizer` (every line should show 1/1 or 2/2).

## Updates and rollback

- Every push to `main` builds a new image. Run the deploy workflow again, or set the repository variable `AUTO_DEPLOY` = `true` to deploy automatically after ci passes.
- Updates roll out one replica at a time (start-first) and roll back by themselves if the new version fails. Manual rollback: `docker service rollback quarterly-earnings-summarizer_app`.
- Stop everything: `docker stack rm quarterly-earnings-summarizer` (the database volume is kept).

## Without GitHub Actions

```bash
git clone <your repository> && cd quarterly-earnings-summarizer
export LLM_API_KEY=... GRAFANA_PASSWORD=... POSTGRES_PASSWORD=...   # or EXTERNAL_DATABASE_URL=... SMALL_SERVER=1 on Azure
export TUNNEL=quick          # or: export CLOUDFLARE_TUNNEL_TOKEN=... for a fixed link
./scripts/deploy-swarm.sh
```
