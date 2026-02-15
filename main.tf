# NOTE:
# Terraform loads and merges all *.tf files in this directory.
# We keep resources split by responsibility for readability:
# - data.tf: data sources (AMI/subnet)
# - security_group.tf: optional SG + rules
# - instance.tf: EC2 instances (nodes)
# - eip.tf: optional Elastic IP per node
# - locals.tf/variables.tf/outputs.tf/providers.tf/versions.tf: supporting config

