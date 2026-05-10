# Heritage VM Create

Terraform-based AWS VM provisioning project for reproducible EC2 environments.

The goal of this repository is to replace manual VM setup with reviewable infrastructure-as-code: instance definitions, storage settings, network/security group options, Elastic IP attachment, remote state guidance, and helper scripts for validation and lifecycle operations.

## What This Repository Demonstrates

- Terraform workflow for creating EC2-based project environments.
- Repeatable VM definitions using input variables and node profiles.
- Optional Elastic IP attachment for selected nodes.
- Optional security group creation and ingress rule management.
- Local validation scripts for Terraform formatting and configuration checks.
- Remote state guidance with S3 backend and DynamoDB locking.
- A helper workflow for extracting parameters from an existing EC2 instance.

The Russian learning guide is kept in `LEARNING_GUIDE_RU.md`.

## Requirements

- Terraform 1.6+.
- AWS account and IAM permissions for the resources you plan to manage.
- AWS credentials configured through an AWS profile, environment variables, or an instance profile.

Check Terraform:

```bash
terraform version
```

## Quick Start

Create a local variables file:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Review and edit `terraform.tfvars`, then run:

```bash
terraform init
terraform plan
terraform apply
```

Destroy the environment:

```bash
terraform destroy
```

Important: `terraform.tfvars` must stay local. It is ignored by Git because it may contain account-specific or sensitive values.

## Helper Scripts

The `scripts/` directory contains wrappers for common operations:

```bash
./scripts/check.sh
./scripts/plan.sh
./scripts/apply.sh
./scripts/apply.sh --auto-approve
./scripts/destroy.sh
./scripts/destroy.sh --auto-approve
```

The validation script is intended to run formatting and validation without requiring a full AWS plan.

If Terraform validation or planning hangs with provider startup timeouts, disabling EC2 metadata lookup often helps in local environments:

```bash
export AWS_EC2_METADATA_DISABLED=true
```

The scripts set `TF_PLUGIN_TIMEOUT=10m` and disable IMDS for validation where appropriate.

## Generate Variables From an Existing Instance

To capture parameters from an existing EC2 instance and generate a `terraform.tfvars` file:

```bash
./scripts/from-instance.sh i-xxxxxxxxxxxxxxxxx --region us-east-1 --out terraform.tfvars
```

Useful source parameters:

- AWS Region.
- AMI ID and OS family.
- Instance type.
- Subnet ID and VPC ID.
- Security group IDs.
- SSH key pair name.
- IAM instance profile.
- Root and attached EBS volumes.
- Public IP and Elastic IP settings.
- Tags.
- Metadata options such as IMDSv2.
- Termination protection.

## Remote State

By default, Terraform uses local state.

For team usage or CI/CD, prefer S3 remote state with DynamoDB locking:

1. Copy `backend.tf.example` to `backend.tf`.
2. Fill in bucket, key, region, and DynamoDB table settings.
3. Run `terraform init` and migrate state when prompted.

Remote state keeps infrastructure changes easier to coordinate and audit.

## AWS Credentials

Option A: AWS CLI profile.

```bash
aws configure --profile heritage
export AWS_PROFILE=heritage
export AWS_REGION=us-east-1
```

Option B: environment variables.

```bash
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY="..."
export AWS_REGION="us-east-1"
```

Option C: IAM role attached to the EC2 instance running Terraform.

For local development, use short-lived credentials where possible. For shared environments, avoid long-lived access keys and prefer least-privilege IAM policies.

## IAM Notes

The exact IAM permissions depend on which options are enabled.

At minimum, review permissions for:

- EC2 instance lifecycle operations.
- Security group and network interface operations.
- Elastic IP operations if `attach_eip` is used.
- IAM `PassRole` if an instance profile is attached to VMs.
- S3 and DynamoDB access if remote state is enabled.

For sandbox learning, broad AWS managed policies can be convenient. For real environments, replace them with scoped policies before applying changes.

## Security Notes

- Do not commit `terraform.tfvars`, AWS credentials, private keys, state files, or generated plans.
- Prefer remote state encryption and DynamoDB locking for shared work.
- Review ingress rules before applying; avoid broad public access unless intentionally required.
- Prefer IMDSv2 for EC2 metadata options.
- Use least-privilege IAM and short-lived credentials where possible.
- Review all generated plans before applying them.

## Project Role

This repository is a small infrastructure-as-code reference for VM bootstrap and repeatability. It is designed to support a broader platform workflow where VM provisioning, Kubernetes preparation, CI/CD, and GitOps delivery are handled as reviewable code rather than manual steps.
