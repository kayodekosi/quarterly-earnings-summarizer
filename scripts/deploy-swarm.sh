#!/usr/bin/env bash
# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
# Creates the Swarm secrets (from environment variables) if they do not exist yet, then deploys the stack.
set -euo pipefail
cd "$(dirname "$0")/.."
STACK="${1:-}"
STACK="$(echo "$STACK" | tr -d ' ')"; [ -n "$STACK" ] || STACK=quarterly-earnings-summarizer
docker info --format '{{.Swarm.LocalNodeState}}' | grep -q active || { echo "Run 'docker swarm init' first."; exit 1; }
need() { if [ -z "$(printenv "$1" || true)" ]; then echo "Set $1 first (export $1=...)"; exit 1; fi; }
export STACK_NAME="$STACK"
# Swarm secrets cannot be changed, so each name carries a fingerprint of its value: a new value = a new secret, picked up on deploy
mk() {
  local h n var; h="$(printf '%s' "$2" | sha256sum | cut -c1-10)"; n="${STACK}_$1_$h"; var="$(echo "$1" | tr '[:lower:]' '[:upper:]')_SECRET"
  docker secret inspect "$n" >/dev/null 2>&1 || { printf '%s' "$2" | docker secret create "$n" - >/dev/null; echo "created secret $n"; }
  export "$var=$n"
}
# SMALL_SERVER=1 (free 1 GB VMs such as Azure B2ats v2): one API replica and no optional extra services
if [ -n "$(printenv SMALL_SERVER || true)" ]; then export APP_REPLICAS="${APP_REPLICAS:-1}" EXTRAS_REPLICAS="${EXTRAS_REPLICAS:-0}" VLLM_REPLICAS="${VLLM_REPLICAS:-0}"; fi
# MONITORING_REPLICAS=0 leaves out this project's Prometheus and Grafana (saves memory when several projects share a small server)
need LLM_API_KEY; need GRAFANA_PASSWORD
DOCS_TOKEN_VALUE="$(printenv DOCS_TOKEN || printf 'docs:%s:%s' "$STACK" "$LLM_API_KEY" | sha256sum | cut -c1-32)"   # stable unless you set DOCS_TOKEN
mk llm_api_key "$LLM_API_KEY"
EXT="$(printenv EXTERNAL_DATABASE_URL || true)"
if [ -n "$EXT" ]; then
  # managed PostgreSQL (e.g. Azure Database for PostgreSQL): no database container; create the pgvector table there once
  export DB_REPLICAS=0
  mk postgres_password "unused-external-database"
  mk database_url "$EXT"
  # with the server's admin link (set by the hub's deploy settings), the project's own database is created on the first deploy
  ADMIN="$(printenv DATABASE_ADMIN_URL || true)"
  if [ -n "$ADMIN" ]; then
    DBN="$(printf '%s' "$EXT" | sed -E 's#^[a-z]+://[^/]+/([^?]*).*#\1#')"
    if printf '%s' "$DBN" | grep -Eq '^[A-Za-z0-9_]{1,63}$'; then
      if docker run --rm pgvector/pgvector:pg16 psql "$ADMIN" -tAc "SELECT 1 FROM pg_database WHERE datname = '$DBN'" | grep -q 1; then echo "Database $DBN exists."
      else echo "Creating the database $DBN..."; docker run --rm pgvector/pgvector:pg16 psql "$ADMIN" -v ON_ERROR_STOP=1 -q -c "CREATE DATABASE \"$DBN\"" || { echo "Could not create the database $DBN. Check DATABASE_ADMIN_URL (symbols in the password written in code: @ as %40, # as %23, / as %2F) and the server's firewall."; exit 1; }; fi
    else echo "The database name in EXTERNAL_DATABASE_URL ($DBN) is not a plain name; skipping the automatic creation."; fi
  fi
  echo "Preparing the managed database (pgvector table)..."
  docker run --rm -i pgvector/pgvector:pg16 psql "$EXT" -v ON_ERROR_STOP=1 -q < db/init.sql || { echo "Could not prepare the database. Check EXTERNAL_DATABASE_URL, the firewall rule and that the VECTOR extension is allowed."; exit 1; }
else
  need POSTGRES_PASSWORD
  mk postgres_password "$POSTGRES_PASSWORD"
  mk database_url "postgresql://app:$POSTGRES_PASSWORD@db:5432/app"
fi
mk docs_token "$DOCS_TOKEN_VALUE"
mk grafana_password "$GRAFANA_PASSWORD"
# OPS_KEY (set by the Agents Hub): the hub signs monitoring links with it, so only people with the right open Grafana and Prometheus
OPSK="$(printenv OPS_KEY || true)"; mk ops_key "${OPSK:-none}"
# Search and events on outside services (Aiven OpenSearch / Valkey): no Elasticsearch or Kafka container then
SEARCH="$(printenv SEARCH_URL || true)"; STREAM="$(printenv STREAM_URL || true)"
mk search_url "${SEARCH:-none}"; mk stream_url "${STREAM:-none}"
DEF_EXTRAS="${EXTRAS_REPLICAS:-1}"
if [ -n "$SEARCH" ]; then export ES_REPLICAS=0; echo "Search: outside service (SEARCH_URL)"; else export ES_REPLICAS="${ES_REPLICAS:-$DEF_EXTRAS}"; fi
if [ -n "$STREAM" ]; then export KAFKA_REPLICAS=0 WORKER_REPLICAS="${WORKER_REPLICAS:-1}"; echo "Events: Valkey stream (STREAM_URL), worker on"; else export KAFKA_REPLICAS="${KAFKA_REPLICAS:-$DEF_EXTRAS}" WORKER_REPLICAS="${WORKER_REPLICAS:-0}"; fi
# Public link through Cloudflare (free): TUNNEL=named needs CLOUDFLARE_TUNNEL_TOKEN, TUNNEL=quick gives a random trycloudflare.com link, TUNNEL=none publishes nothing
TUNNEL="$(printenv TUNNEL || echo auto)"
if [ "$TUNNEL" = auto ]; then if [ -n "$(printenv CLOUDFLARE_TUNNEL_TOKEN || true)" ]; then TUNNEL=named; else TUNNEL=quick; fi; fi
EXTRA=()
case "$TUNNEL" in
  named) need CLOUDFLARE_TUNNEL_TOKEN; export CLOUDFLARE_TUNNEL_TOKEN; EXTRA=(-c deploy/cloudflare-tunnel.yml) ;;
  quick) EXTRA=(-c deploy/cloudflare-quick-tunnel.yml) ;;
  none) ;;
  *) echo "TUNNEL must be named, quick, none or auto"; exit 1 ;;
esac
# Ports on the server itself: off by default (the tunnel is the way in); on with PUBLISH_PORTS=1, and always when there is no tunnel
if [ "$TUNNEL" = none ] || [ -n "$(printenv PUBLISH_PORTS || true)" ]; then EXTRA+=(-c deploy/ports.yml); echo "Publishing ports ${APP_PORT:-8000} (app), ${GRAFANA_PORT:-3000} (Grafana), ${PROMETHEUS_PORT:-9090} (Prometheus)"; fi
# config files: a new name whenever their content changes (Docker cannot update a config in place)
export CONFIG_VERSION="$(cat db/init.sql monitoring/prometheus.yml monitoring/swarm/grafana-datasource.yml monitoring/grafana/provisioning/dashboards/dashboards.yml monitoring/grafana/dashboards/app.json 2>/dev/null | sha256sum | cut -c1-10)"
docker stack deploy --with-registry-auth -c docker-stack.yml "${EXTRA[@]}" "$STACK"
echo "Deployed stack $STACK. Check: docker stack services $STACK"
# Tell the Agents Hub the public link and memory, now and every 2 minutes, and carry out its Hosting buttons (scripts/report-link.sh)
bash scripts/report-link.sh "$STACK" setup || true
# Remove this project's old secrets (in-use ones are kept by Docker); give the update a moment first
( sleep 60; docker secret ls --format '{{.Name}}' | grep "^${STACK}_" | while read -r old; do docker secret rm "$old" >/dev/null 2>&1 || true; done
  docker config ls --format '{{.Name}}' | grep "^${STACK}_" | grep -v "_${CONFIG_VERSION}$" | while read -r old; do docker config rm "$old" >/dev/null 2>&1 || true; done ) >/dev/null 2>&1 &
if [ "$TUNNEL" = quick ]; then
  echo "Waiting for the public link..."
  for i in $(seq 1 30); do
    URL="$(docker service logs --raw "${STACK}_tunnel" 2>&1 | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -1 || true)"
    [ -n "$URL" ] && { echo "Public link: $URL"; break; }; sleep 5
  done
  [ -n "${URL:-}" ] || echo "No link yet. Run later: ./scripts/tunnel-url.sh $STACK"
elif [ "$TUNNEL" = named ]; then
  echo "Public link: the hostname you set for this tunnel in Cloudflare (Zero Trust > Networks > Tunnels)."
fi
