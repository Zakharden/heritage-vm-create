#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd_root
need_cmd terraform
maybe_disable_imds

AUTO_APPROVE="false"
if [[ "${1:-}" == "--auto-approve" ]]; then
  AUTO_APPROVE="true"
  shift
fi

if [[ -f plan.tfplan ]]; then
  log "Using existing plan.tfplan"
else
  "$ROOT_DIR/scripts/plan.sh"
fi

log "terraform apply"
if [[ "$AUTO_APPROVE" == "true" ]]; then
  terraform apply -input=false -auto-approve plan.tfplan
else
  terraform apply plan.tfplan
fi

log "Done"
