# Operations - Quarterly Earnings Summarizer

## Local

```bash
make up      # build and start
make logs    # follow the app logs
make test    # unit tests
make eval    # evaluation set against the running API
make down
```

## Docker Swarm

1. Create the swarm on the manager: `docker swarm init` (add workers with the printed `docker swarm join` command).
2. Label the node that keeps the database data: `docker node update --label-add db=true <node>`.
3. Build and push the image (CI does this on every push to `main`): `docker build -t ghcr.io/your-github-user/quarterly-earnings-summarizer:latest . && docker push ghcr.io/your-github-user/quarterly-earnings-summarizer:latest`.
4. Export `LLM_API_KEY`, `POSTGRES_PASSWORD` and `GRAFANA_PASSWORD`, then run `./scripts/deploy-swarm.sh`.
5. Scale the API: `docker service scale quarterly-earnings-summarizer_app=4`.
6. Roll out a new image: `docker service update --image ghcr.io/your-github-user/quarterly-earnings-summarizer:<tag> quarterly-earnings-summarizer_app` (start-first, one at a time, automatic rollback on failure).

## Backups

Run `docker exec <db container> pg_dump -U app app > backup.sql` on a schedule and copy the file off the node.

## Monitoring

- `app_requests_total{endpoint,outcome}` - requests by result (ok, refused, error)
- `app_request_seconds` - latency histogram (the dashboard shows p95)
- `app_refusals_total{reason}` - guardrail refusals

---
Copyright (c) 2026 Kayode Okosi.
