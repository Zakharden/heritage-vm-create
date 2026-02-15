#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd_root
need_cmd terraform
maybe_disable_imds

"$ROOT_DIR/scripts/check.sh"

if command -v aws >/dev/null 2>&1; then
  log "aws sts get-caller-identity"
  if ! aws_whoami >/dev/null 2>&1; then
    log "WARN: aws sts get-caller-identity failed (continuing to terraform plan)"
  fi
else
  log "aws CLI not found; continuing (Terraform may still work if credentials are provided via another method)"
fi

log "terraform init"
terraform init -input=false >/dev/null

log "terraform plan"
terraform plan -input=false -out=plan.tfplan

log "Plan saved to plan.tfplan"
