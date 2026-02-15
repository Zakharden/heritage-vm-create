data "aws_subnet" "selected" {
  count = var.create_security_group ? 1 : 0
  id    = var.subnet_id
}

# Validate that the AMI exists and is accessible before any resources are created.
data "aws_ami" "selected" {
  count = length(var.nodes) > 0 ? 1 : 0

  filter {
    name   = "image-id"
    values = [var.ami_id]
  }

  owners = var.ami_owners
}
