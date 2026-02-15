#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

usage() {
  cat <<'USAGE'
Usage:
  ./scripts/from-instance.sh <instance-id> [--region us-east-1] [--out terraform.tfvars]

Description:
  Reads settings of an existing EC2 instance and prints a terraform.tfvars snippet
  that matches this repo variables as closely as possible.
USAGE
}

INSTANCE_ID="${1:-}"
[[ -n "$INSTANCE_ID" ]] || { usage; exit 2; }
shift || true

REGION=""
OUT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --region)
      REGION="${2:-}"
      shift 2
      ;;
    --out)
      OUT="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

need_cmd aws
need_cmd python3
maybe_disable_imds

if [[ -z "$REGION" ]]; then
  REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-}}"
fi
if [[ -z "$REGION" ]]; then
  REGION="$(aws configure get region 2>/dev/null || true)"
fi
[[ -n "$REGION" ]] || die "Region is required. Set AWS_REGION/AWS_DEFAULT_REGION or pass --region."

TFVARS="$(
  python3 - "$INSTANCE_ID" "$REGION" <<'PY'
import json
import subprocess
import sys

instance_id = sys.argv[1]
region = sys.argv[2]

def aws_json(args):
    out = subprocess.check_output(["aws", *args, "--region", region, "--output", "json"], text=True)
    return json.loads(out)

data = aws_json(["ec2", "describe-instances", "--instance-ids", instance_id])
inst = data["Reservations"][0]["Instances"][0]

image_id = inst["ImageId"]
instance_type = inst["InstanceType"]
subnet_id = inst.get("SubnetId")
sg_ids = [x["GroupId"] for x in inst.get("SecurityGroups", [])]
key_name = inst.get("KeyName")

profile_arn = None
if inst.get("IamInstanceProfile"):
    profile_arn = inst["IamInstanceProfile"].get("Arn")
iam_instance_profile = profile_arn.split("/")[-1] if profile_arn else None

metadata = inst.get("MetadataOptions", {}) or {}
http_tokens = (metadata.get("HttpTokens") or "optional").lower()
imds_http_tokens = "required" if http_tokens == "required" else "optional"

disable_api_termination = bool(inst.get("DisableApiTermination", False))
monitoring = (inst.get("Monitoring", {}) or {}).get("State") == "enabled"
ebs_optimized = bool(inst.get("EbsOptimized", False))

attach_eip = False
assoc = None
if inst.get("NetworkInterfaces"):
    assoc = (inst["NetworkInterfaces"][0].get("Association") or {})
if assoc and assoc.get("AllocationId"):
    attach_eip = True

associate_public_ip_address = bool(inst.get("PublicIpAddress"))

name_tag = None
for t in inst.get("Tags", []) or []:
    if t.get("Key") == "Name":
        name_tag = t.get("Value")
        break

tags = {t["Key"]: t["Value"] for t in inst.get("Tags", []) if t.get("Key") and t.get("Key") != "Name"}

bdm = inst.get("BlockDeviceMappings", []) or []
root_dev = inst.get("RootDeviceName")
volume_ids = []
for m in bdm:
    ebs = m.get("Ebs") or {}
    vid = ebs.get("VolumeId")
    if vid:
        volume_ids.append(vid)

vol_by_id = {}
if volume_ids:
    vols = aws_json(["ec2", "describe-volumes", "--volume-ids", *volume_ids])["Volumes"]
    for v in vols:
        vol_by_id[v["VolumeId"]] = v

root_vars = {}
extra_devices = []

for m in bdm:
    dev = m.get("DeviceName")
    ebs = m.get("Ebs") or {}
    vid = ebs.get("VolumeId")
    if not dev or not vid:
        continue
    v = vol_by_id.get(vid, {})
    common = {
        "device_name": dev,
        "volume_size_gb": v.get("Size"),
        "volume_type": v.get("VolumeType"),
        "encrypted": v.get("Encrypted"),
        "kms_key_id": v.get("KmsKeyId"),
        "iops": v.get("Iops"),
        "throughput": v.get("Throughput"),
        "delete_on_termination": ebs.get("DeleteOnTermination"),
    }
    if dev == root_dev:
        root_vars = common
    else:
        extra_devices.append(common)

def hcl_str(s):
    return json.dumps(s)

lines = []
lines.append(f'aws_region = {hcl_str(region)}')
lines.append('')
lines.append(f'ami_id = {hcl_str(image_id)}')
lines.append('# If plan can not find the AMI, set ami_owners (owner id or aws-marketplace/amazon).')
lines.append('# ami_owners = ["self", "amazon", "aws-marketplace"]')
lines.append('')
lines.append(f'subnet_id = {hcl_str(subnet_id)}')
lines.append(f'associate_public_ip_address = {str(associate_public_ip_address).lower()}')
lines.append('')
lines.append('create_security_group = false')
lines.append('vpc_security_group_ids = [' + ", ".join(hcl_str(x) for x in sg_ids) + ']')
lines.append('')
if key_name:
    lines.append(f'key_name = {hcl_str(key_name)}')
else:
    lines.append('# key_name = "your-keypair-name"')
if iam_instance_profile:
    lines.append(f'iam_instance_profile = {hcl_str(iam_instance_profile)}')
else:
    lines.append('# iam_instance_profile = "your-instance-profile"')
lines.append('')

# Flavor/template derived from the instance.
root_size = int(root_vars.get("volume_size_gb") or 40)
lines.append('flavors = {')
lines.append('  default = {')
lines.append(f'    instance_type       = {hcl_str(instance_type)}')
lines.append(f'    root_volume_size_gb = {root_size}')
lines.append('  }')
lines.append('}')
lines.append('')

node_name = name_tag or instance_id
lines.append('nodes = {')
lines.append(f'  {hcl_str(node_name)} = {{')
lines.append('    role   = "worker"')
lines.append('    flavor = "default"')
if attach_eip:
    lines.append('    attach_eip = true')
lines.append('  }')
lines.append('}')
lines.append('')

lines.append(f'imds_http_tokens = {hcl_str(imds_http_tokens)}')
lines.append(f'disable_api_termination = {str(disable_api_termination).lower()}')
lines.append(f'monitoring = {str(monitoring).lower()}')
lines.append(f'ebs_optimized = {str(ebs_optimized).lower()}')
lines.append('')

if root_vars.get("volume_type"):
    lines.append(f'root_volume_type = {hcl_str(root_vars.get("volume_type"))}')
if root_vars.get("iops") is not None:
    lines.append(f'root_iops = {int(root_vars.get("iops"))}')
if root_vars.get("throughput") is not None:
    lines.append(f'root_throughput = {int(root_vars.get("throughput"))}')
if root_vars.get("encrypted") is not None:
    lines.append(f'root_encrypted = {str(bool(root_vars.get("encrypted"))).lower()}')
if root_vars.get("kms_key_id"):
    lines.append(f'root_kms_key_id = {hcl_str(root_vars.get("kms_key_id"))}')
if root_vars.get("delete_on_termination") is not None:
    lines.append(f'root_delete_on_termination = {str(bool(root_vars.get("delete_on_termination"))).lower()}')
lines.append('')

if extra_devices:
    lines.append('ebs_block_devices = [')
    for d in extra_devices:
        lines.append('  {')
        lines.append(f'    device_name    = {hcl_str(d["device_name"])}')
        if d.get("volume_size_gb") is not None:
            lines.append(f'    volume_size_gb = {int(d["volume_size_gb"])}')
        if d.get("volume_type"):
            lines.append(f'    volume_type    = {hcl_str(d["volume_type"])}')
        if d.get("encrypted") is not None:
            lines.append(f'    encrypted      = {str(bool(d.get("encrypted"))).lower()}')
        if d.get("kms_key_id"):
            lines.append(f'    kms_key_id     = {hcl_str(d.get("kms_key_id"))}')
        if d.get("iops") is not None:
            lines.append(f'    iops           = {int(d.get("iops"))}')
        if d.get("throughput") is not None:
            lines.append(f'    throughput     = {int(d.get("throughput"))}')
        if d.get("delete_on_termination") is not None:
            lines.append(f'    delete_on_termination = {str(bool(d.get("delete_on_termination"))).lower()}')
        lines.append('  },')
    lines.append(']')
    lines.append('')

if tags:
    lines.append('tags = {')
    for k in sorted(tags.keys()):
        # Skip empty values
        v = tags[k]
        if v is None:
            continue
        lines.append(f'  {hcl_str(k)} = {hcl_str(v)}')
    lines.append('}')

print("\n".join(lines))
PY
)"

if [[ -n "$OUT" ]]; then
  log "Writing to $OUT"
  printf "%s\n" "$TFVARS" >"$OUT"
else
  printf "%s\n" "$TFVARS"
fi
