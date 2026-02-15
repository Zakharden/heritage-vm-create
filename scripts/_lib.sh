#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Defaults for CI/automation-friendly Terraform runs.
export TF_IN_AUTOMATION="${TF_IN_AUTOMATION:-1}"
export TF_PLUGIN_TIMEOUT="${TF_PLUGIN_TIMEOUT:-10m}"

log() {
  echo "[$(date +%H:%M:%S)] $*"
}

die() {
  echo "ERROR: $*" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing command: $1"
}

is_ec2() {
  local uuid=""
  if [[ -r /sys/hypervisor/uuid ]]; then
    uuid="$(cat /sys/hypervisor/uuid 2>/dev/null || true)"
  elif [[ -r /sys/class/dmi/id/product_uuid ]]; then
    uuid="$(cat /sys/class/dmi/id/product_uuid 2>/dev/null || true)"
  fi

  shopt -s nocasematch
  if [[ "$uuid" == ec2* ]]; then
    shopt -u nocasematch
    return 0
  fi
  shopt -u nocasematch

  return 1
}

maybe_disable_imds() {
  # Respect explicit user choice.
  if [[ -n "${AWS_EC2_METADATA_DISABLED:-}" ]]; then
    return 0
  fi

  # If user supplied credentials explicitly, avoid slow/blocked IMDS fallback.
  if [[ -n "${AWS_ACCESS_KEY_ID:-}" || -n "${AWS_PROFILE:-}" || -n "${AWS_WEB_IDENTITY_TOKEN_FILE:-}" ]]; then
    export AWS_EC2_METADATA_DISABLED=true
    return 0
  fi

  # Outside EC2 there's never IMDS, so disable to prevent hangs.
  if ! is_ec2; then
    export AWS_EC2_METADATA_DISABLED=true
    return 0
  fi

  # On EC2: if IMDS is unreachable quickly, disable to prevent Terraform/provider startup timeouts.
  if command -v curl >/dev/null 2>&1; then
    if ! curl -sS --connect-timeout 0.2 --max-time 0.5 http://169.254.169.254/latest/meta-data/ >/dev/null; then
      export AWS_EC2_METADATA_DISABLED=true
    fi
  fi
}

cd_root() {
  cd "$ROOT_DIR"
}

aws_whoami() {
  if command -v aws >/dev/null 2>&1; then
    aws sts get-caller-identity --output json
  else
    die "aws CLI is not installed"
  fi
}
