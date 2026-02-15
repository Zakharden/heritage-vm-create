#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd_root
need_cmd terraform

# `terraform validate` should not depend on EC2 IMDS. Disabling it by default prevents
# provider startup hangs in environments where IMDS is slow/blocked.
export AWS_EC2_METADATA_DISABLED="${AWS_EC2_METADATA_DISABLED:-true}"

log "terraform fmt"
terraform fmt -check -diff

log "terraform init (no backend)"
terraform init -backend=false -input=false >/dev/null

log "terraform validate"
terraform validate >/dev/null

log "OK"
