#!/usr/bin/env bash
# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
# Keeps the Agents Hub up to date about this project and carries out its Hosting buttons (pause / resume, monitoring on / off).
# Every 2 minutes (cron, added by deploy-swarm.sh through "setup") it reports the public link, whether the app runs, how much memory this
# project uses and how much the server has left; the hub answers with what it wants. It only ever scales this project's own services.
# Needs HUB_URL, HUB_AGENT and HUB_DEPLOY_TOKEN (saved in .hub by setup); without them it does nothing.
set -uo pipefail
cd "$(dirname "$0")/.."
STACK="${1:-quarterly-earnings-summarizer}"; MODE="${2:-}"; CONF=".hub"; PAUSED=".paused"
MON_SVCS="grafana prometheus otel-collector"
if [ "$MODE" = setup ]; then
  if [ -n "${HUB_URL:-}" ] && [ -n "${HUB_AGENT:-}" ] && [ -n "${HUB_DEPLOY_TOKEN:-}" ]; then
    ( umask 077; printf 'HUB_URL=%q\nHUB_AGENT=%q\nHUB_DEPLOY_TOKEN=%q\nPUBLIC_URL=%q\n' "$HUB_URL" "$HUB_AGENT" "$HUB_DEPLOY_TOKEN" "${PUBLIC_URL:-}" > "$CONF" )
    LINE="*/2 * * * * cd $PWD && bash scripts/report-link.sh $STACK >/dev/null 2>&1"
    ( crontab -l 2>/dev/null | grep -vF "scripts/report-link.sh $STACK" ; echo "$LINE" ) | crontab - 2>/dev/null || echo "Could not add the cron job (is cron installed?)"
  fi
  rm -f "$PAUSED"; MODE=force          # a fresh deploy starts the project; if the hub still wants it paused, it is paused again below
fi
[ -f "$CONF" ] || exit 0
. "./$CONF"
[ -n "${HUB_URL:-}" ] && [ -n "${HUB_AGENT:-}" ] && [ -n "${HUB_DEPLOY_TOKEN:-}" ] || exit 0
if command -v flock >/dev/null 2>&1; then exec 9>"/tmp/report-link-$STACK.lock"; flock -n 9 || exit 0; fi   # one run at a time

svcs() { docker service ls --format '{{.Name}} {{.Replicas}}' 2>/dev/null | grep "^${STACK}_" || true; }
running() { svcs | grep -q "^${STACK}_app [1-9]"; }
want_of() { svcs | awk -v n="${STACK}_$1" '$1 == n { split($2, a, "/"); print a[2] + 0 }'; }      # desired replicas of one service
mon_state() {                                                                                    # 1 on, 0 off, null = no monitoring here
  local s r any=0 on=0
  for s in $MON_SVCS; do r="$(want_of "$s")"; [ -n "$r" ] || continue; any=1; [ "$r" -gt 0 ] && on=1; done
  [ "$any" = 1 ] && echo "$on" || echo null
}
mem_mb() {
  docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' 2>/dev/null | awk -v p="${STACK}_" 'index($1, p) == 1 {
    v = $2; u = v; gsub(/[0-9.]/, "", u); gsub(/[^0-9.]/, "", v)
    if (u == "GiB") v *= 1024; else if (u == "KiB" || u == "kB") v /= 1024; else if (u == "B") v /= 1048576
    t += v } END { printf "%d", t }'
}
meminfo() { awk -v k="$1:" '$1 == k { printf "%d", $2 / 1024 }' /proc/meminfo 2>/dev/null; }
do_pause() {
  [ -f "$PAUSED" ] && return 0
  ( umask 077; svcs | awk '{ split($2, a, "/"); print $1, a[2] + 0 }' > "$PAUSED" )               # how many of each, to start them again
  awk '{ print $1 }' "$PAUSED" | while read -r s; do docker service scale -d "$s=0" >/dev/null 2>&1 || true; done
  echo "Paused $STACK (memory freed)."
}
do_resume() {
  [ -f "$PAUSED" ] || return 0
  while read -r s n; do [ -n "$s" ] && docker service scale -d "$s=${n:-1}" >/dev/null 2>&1 || true; done < "$PAUSED"
  rm -f "$PAUSED"; echo "Resumed $STACK."
}
set_mon() {
  local s; [ -f "$PAUSED" ] && return 0
  for s in $MON_SVCS; do [ -n "$(want_of "$s")" ] && docker service scale -d "${STACK}_$s=$1" >/dev/null 2>&1 || true; done
  echo "Monitoring of $STACK switched $([ "$1" = 1 ] && echo on || echo off)."
}
link() {
  if [ -n "${PUBLIC_URL:-}" ]; then
    URL="$PUBLIC_URL"; KIND=named
    case "$URL" in https://*) ;; http://*) URL="https://${URL#http://}" ;; *) URL="https://$URL" ;; esac
  else
    URL=""; KIND=quick
    for i in $(seq 1 12); do
      URL="$(docker service logs --raw --since 24h "${STACK}_tunnel" 2>&1 | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -1)"
      [ -n "$URL" ] || [ "$MODE" != force ] && break; sleep 5
    done
  fi
}
report() {
  local paused=false status
  if [ -f "$PAUSED" ]; then paused=true; status=paused; URL=""; KIND="${KIND:-quick}"; else link; status=up; running || status=down; fi
  RESP="$(curl -fsS -m 20 -X POST "$HUB_URL/api/deploy-link" -H "authorization: Bearer $HUB_DEPLOY_TOKEN" -H 'content-type: application/json' \
    -d "{\"v\":2,\"agent\":\"$HUB_AGENT\",\"url\":\"$URL\",\"kind\":\"$KIND\",\"status\":\"$status\",\"paused\":$paused,\"monitoring\":$(mon_state),\"mem_mb\":$(mem_mb),\"avail_mb\":$(meminfo MemAvailable),\"total_mb\":$(meminfo MemTotal),\"host\":\"$(hostname | tr -cd 'A-Za-z0-9._-')\"}" 2>/dev/null)" \
    || { echo "Could not reach the hub (it will retry in 2 minutes)."; return 1; }
  echo "Reported to the hub: ${URL:-no link} ($status)"
}

if [ "$MODE" = force ]; then for i in $(seq 1 24); do running && break; sleep 5; done; fi
report || exit 0
WANT_P="$(printf '%s' "$RESP" | grep -o '"wantPaused": *[01]' | tr -dc '01')"
WANT_M="$(printf '%s' "$RESP" | grep -o '"wantMonitoring": *-\{0,1\}[01]' | sed 's/.*: *//')"
CHANGED=0
if [ "$WANT_P" = 1 ] && [ ! -f "$PAUSED" ]; then do_pause; CHANGED=1; fi
if [ "$WANT_P" = 0 ] && [ -f "$PAUSED" ]; then do_resume; CHANGED=1; sleep 20; fi
if [ ! -f "$PAUSED" ] && { [ "$WANT_M" = 0 ] || [ "$WANT_M" = 1 ]; }; then
  M="$(mon_state)"; if [ "$M" != null ] && [ "$M" != "$WANT_M" ]; then set_mon "$WANT_M"; CHANGED=1; fi
fi
if [ "$CHANGED" = 1 ]; then sleep 5; report >/dev/null || true; fi                                # show the new state straight away
