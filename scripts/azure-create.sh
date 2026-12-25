#!/usr/bin/env bash
# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
# Prepares Azure free-tier hosting for this project with the Azure CLI (run in Azure Cloud Shell, or anywhere after: az login).
# All your projects share ONE free VM (a one-node Docker Swarm) and ONE free PostgreSQL server; each project gets its own database.
# The first run creates the VM (Standard_B2ats_v2) and the PostgreSQL server (Burstable B1ms, 32 GB, pgvector allowed); later runs reuse them.
# Check your free amounts first (portal: Cost Management / Free services).
# Usage: DB_PASSWORD='a-strong-password' bash azure-create.sh [region]      (DB_PASSWORD: the same one every time)
# Options: VM_SIZE=Standard_B2pts_v2 (one size only), DB_REGION=northeurope (database in another region), RG=<group> (keep the same for all projects)
set -euo pipefail
REGION="${1:-uksouth}"
RG="${RG:-free-swarm-rg}"; VM="${VM:-free-swarm-vm}"
# Free VM sizes, tried in order when one is out of capacity in the region (B2pts v2 is Arm, which the images support)
SIZES="${VM_SIZE:-Standard_B2ats_v2 Standard_B2pts_v2 Standard_B1s}"
DBNAME="${DBNAME:-quarterly_earnings_summarizer}"
: "${DB_PASSWORD:?Set DB_PASSWORD first, e.g. DB_PASSWORD='Long-Random-Pass-123' bash azure-create.sh}"
az group create -n "$RG" -l "$REGION" -o none
RGLOC="$(az group show -n "$RG" --query location -o tsv)"
[ "$RGLOC" = "$REGION" ] || echo "Note: the resource group $RG is in $RGLOC, so the VM and database go there (to use $REGION: RG=free-swarm-$REGION-rg bash azure-create.sh $REGION)."
if az vm show -g "$RG" -n "$VM" -o none 2>/dev/null; then echo "Reusing the VM $VM."; else
  MADE=""
  for SIZE in $SIZES; do
    case "$SIZE" in *[0-9]p*_v*|*[0-9]*ps_v*) IMG=Canonical:ubuntu-24_04-lts:server-arm64:latest ;; *) IMG=Canonical:ubuntu-24_04-lts:server:latest ;; esac
    echo "Creating the VM ($SIZE)..."
    if az vm create -g "$RG" -n "$VM" -l "$RGLOC" --image "$IMG" --size "$SIZE" --admin-username azureuser --generate-ssh-keys --os-disk-size-gb 64 --public-ip-sku Standard -o none 2>/tmp/vm-error.txt; then MADE="$SIZE"; break; fi
    if grep -qiE 'SkuNotAvailable|Capacity|not available|AllocationFailed|ZonalAllocation' /tmp/vm-error.txt; then
      echo "  $SIZE is not available in $RGLOC right now; trying the next free size."
      # a failed attempt can leave the VM record behind; remove it so the next size is a fresh VM, not a resize
      az vm delete -g "$RG" -n "$VM" --yes -o none 2>/dev/null || true
    else cat /tmp/vm-error.txt; exit 1; fi
  done
  [ -n "$MADE" ] || { echo "No free VM size is available to your subscription in $RGLOC. Check which regions allow them: az vm list-skus -l <region> --size Standard_B --query \"[].[name, length(restrictions)]\" -o tsv   (0 = allowed). Then: RG=free-swarm-<region>-rg DB_PASSWORD=... bash azure-create.sh <region>"; exit 1; }
  echo "VM created: $MADE"
fi
IP="$(az vm show -d -g "$RG" -n "$VM" --query publicIps -o tsv)"
SERVER="$(az postgres flexible-server list -g "$RG" --query '[0].name' -o tsv 2>/dev/null || true)"
if [ -n "$SERVER" ]; then echo "Reusing the PostgreSQL server $SERVER."; else
  SERVER="free-swarm-db-$RANDOM$RANDOM"
  echo "Creating the PostgreSQL server $SERVER in ${DB_REGION:-$RGLOC} (takes a few minutes)..."
  echo "  (If Azure reports no capacity, run again with DB_REGION=northeurope, or westeurope: the database may sit in another region than the VM.)"
  [ -n "${DB_REGION:-}" ] && echo "  Database region: $DB_REGION"
  az postgres flexible-server create -g "$RG" -n "$SERVER" -l "${DB_REGION:-$RGLOC}" --tier Burstable --sku-name Standard_B1ms --storage-size 32 --version 16 --admin-user appadmin --admin-password "$DB_PASSWORD" --public-access "$IP" --yes -o none
  az postgres flexible-server parameter set -g "$RG" --server-name "$SERVER" --name azure.extensions --value VECTOR -o none
fi
# newer Azure CLI: --name; older: --database-name
az postgres flexible-server db create -g "$RG" --server-name "$SERVER" --name "$DBNAME" -o none 2>/dev/null || az postgres flexible-server db create -g "$RG" --server-name "$SERVER" --database-name "$DBNAME" -o none
cat <<EOT

Done.
  VM:        ssh azureuser@$IP   (key: ~/.ssh/id_rsa)
  Database:  postgresql://appadmin:<DB_PASSWORD>@$SERVER.postgres.database.azure.com:5432/$DBNAME?sslmode=require

GitHub secrets of THIS project's repository (deploy workflow):
  SWARM_HOST=$IP  SWARM_USER=azureuser  SWARM_SSH_KEY=(contents of ~/.ssh/id_rsa)
  EXTERNAL_DATABASE_URL=(the database line above, with your password)
and the repository variable SMALL_SERVER=1.
First time only, on the VM: bash setup-free-vm.sh (twice).
Remove only this project:  on the VM: docker stack rm quarterly-earnings-summarizer   and here: az postgres flexible-server db delete -g $RG -s $SERVER -d $DBNAME
Remove everything:         az group delete -n $RG
EOT
