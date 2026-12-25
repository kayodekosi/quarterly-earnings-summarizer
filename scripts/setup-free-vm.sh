#!/usr/bin/env bash
# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
# One-time setup of a fresh Ubuntu server (for example an Oracle Cloud Always Free Ampere VM) as a one-node Docker Swarm.
# Run on the server:  bash setup-free-vm.sh
set -euo pipefail
if ! command -v docker >/dev/null; then
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
  echo "Docker installed. Log out and back in (or run: newgrp docker), then run this script again."
  exit 0
fi
docker info --format '{{.Swarm.LocalNodeState}}' | grep -q active || docker swarm init --advertise-addr "$(hostname -I | awk '{print $1}')"
NODE="$(docker node ls --format '{{.Hostname}}' --filter role=manager | head -1)"
docker node update --label-add db=true "$NODE" >/dev/null
# A little swap helps small servers survive memory spikes
if [ "$(free -m | awk '/Mem:/{print $2}')" -lt 4000 ] && ! swapon --show | grep -q .; then
  sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile >/dev/null && sudo swapon /swapfile && echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi
mkdir -p ~/apps/quarterly-earnings-summarizer
echo "Ready: one-node swarm on $NODE (labelled db=true). Next: run the Deploy workflow on GitHub, or copy the repository here and run ./scripts/deploy-swarm.sh"
