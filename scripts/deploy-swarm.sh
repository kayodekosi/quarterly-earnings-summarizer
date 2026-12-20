#!/usr/bin/env bash
# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
# Creates the Swarm secrets (from environment variables) if they do not exist yet, then deploys the stack.
set -euo pipefail
STACK="${1:-}"
STACK="$(echo "$STACK" | tr -d ' ')"; [ -n "$STACK" ] || STACK=quarterly-earnings-summarizer
docker info --format '{{.Swarm.LocalNodeState}}' | grep -q active || { echo "Run 'docker swarm init' first."; exit 1; }
need() { if [ -z "$(printenv "$1" || true)" ]; then echo "Set $1 first (export $1=...)"; exit 1; fi; }
mk() { docker secret inspect "$1" >/dev/null 2>&1 || { printf '%s' "$2" | docker secret create "$1" - >/dev/null; echo "created secret $1"; }; }
need LLM_API_KEY; need POSTGRES_PASSWORD; need GRAFANA_PASSWORD
DOCS_TOKEN_VALUE="$(printenv DOCS_TOKEN || openssl rand -hex 16)"
mk llm_api_key "$LLM_API_KEY"
mk postgres_password "$POSTGRES_PASSWORD"
mk database_url "postgresql://app:$POSTGRES_PASSWORD@db:5432/app"
mk docs_token "$DOCS_TOKEN_VALUE"
mk grafana_password "$GRAFANA_PASSWORD"
docker stack deploy --with-registry-auth -c docker-stack.yml "$STACK"
echo "Deployed stack $STACK. Check: docker stack services $STACK"
