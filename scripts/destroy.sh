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

log "terraform init"
terraform init -input=false >/dev/null

log "terraform destroy"
if [[ "$AUTO_APPROVE" == "true" ]]; then
  terraform destroy -input=false -auto-approve
else
  terraform destroy
fi

log "Done"
