#!/usr/bin/env bash
# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
# Prints the public trycloudflare.com link of the quick tunnel.
STACK="${1:-quarterly-earnings-summarizer}"
docker service logs --raw "${STACK}_tunnel" 2>&1 | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -1 | grep . || echo "No link found. Is the tunnel running? docker service ps ${STACK}_tunnel"
