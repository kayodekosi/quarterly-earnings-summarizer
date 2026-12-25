#!/usr/bin/env bash
# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
# Tells the Agents Hub this project's public link, so it shows under the hub's "Project code" button.
# deploy-swarm.sh runs it with "setup" (saves the settings, adds a 5-minute cron job); cron then reports again whenever the link or the state changes
# (the free trycloudflare.com link changes when the tunnel restarts). Needs HUB_URL, HUB_AGENT and HUB_DEPLOY_TOKEN; without them it does nothing.
set -uo pipefail
cd "$(dirname "$0")/.."
STACK="${1:-quarterly-earnings-summarizer}"; MODE="${2:-}"; CONF=".hub"
if [ "$MODE" = setup ]; then
  if [ -n "${HUB_URL:-}" ] && [ -n "${HUB_AGENT:-}" ] && [ -n "${HUB_DEPLOY_TOKEN:-}" ]; then
    ( umask 077; printf 'HUB_URL=%q\nHUB_AGENT=%q\nHUB_DEPLOY_TOKEN=%q\nPUBLIC_URL=%q\n' "$HUB_URL" "$HUB_AGENT" "$HUB_DEPLOY_TOKEN" "${PUBLIC_URL:-}" > "$CONF" )
    LINE="*/5 * * * * cd $PWD && bash scripts/report-link.sh $STACK >/dev/null 2>&1"
    ( crontab -l 2>/dev/null | grep -vF "scripts/report-link.sh $STACK" ; echo "$LINE" ) | crontab - 2>/dev/null || echo "Could not add the cron job (is cron installed?)"
  fi
  rm -f .last-link; MODE=force
fi
[ -f "$CONF" ] || exit 0
. "./$CONF"
[ -n "${HUB_URL:-}" ] && [ -n "${HUB_AGENT:-}" ] && [ -n "${HUB_DEPLOY_TOKEN:-}" ] || exit 0
running() { docker service ls --format '{{.Name}} {{.Replicas}}' 2>/dev/null | grep -q "^${STACK}_app [1-9]"; }
if [ "$MODE" = force ]; then for i in $(seq 1 24); do running && break; sleep 5; done; fi
if [ -n "${PUBLIC_URL:-}" ]; then
  URL="$PUBLIC_URL"; KIND=named
  case "$URL" in https://*) ;; http://*) URL="https://${URL#http://}" ;; *) URL="https://$URL" ;; esac
else
  URL=""; KIND=quick
  for i in $(seq 1 12); do
    URL="$(docker service logs --raw "${STACK}_tunnel" 2>&1 | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -1)"
    [ -n "$URL" ] || [ "$MODE" != force ] && break; sleep 5
  done
fi
STATUS=up; running || STATUS=down
NOW="$URL|$STATUS"
if [ "$MODE" != force ] && [ -f .last-link ] && [ "$(cat .last-link)" = "$NOW" ]; then exit 0; fi
if curl -fsS -m 20 -X POST "$HUB_URL/api/deploy-link" -H "authorization: Bearer $HUB_DEPLOY_TOKEN" -H 'content-type: application/json' \
     -d "{\"agent\":\"$HUB_AGENT\",\"url\":\"$URL\",\"kind\":\"$KIND\",\"status\":\"$STATUS\"}" >/dev/null; then
  echo "$NOW" > .last-link; echo "Reported to the hub: ${URL:-no link yet} ($STATUS)"
else
  echo "Could not report the link to the hub (it will retry in 5 minutes)."
fi
