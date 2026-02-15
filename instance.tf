resource "aws_instance" "node" {
  for_each = local.nodes

  ami           = data.aws_ami.selected[0].id
  instance_type = each.value.instance_type

  subnet_id              = var.subnet_id
  vpc_security_group_ids = local.vm_security_group_ids

  key_name             = var.key_name
  iam_instance_profile = var.iam_instance_profile

  associate_public_ip_address = each.value.associate_public_ip_address
  private_ip                  = each.value.private_ip

  monitoring              = var.monitoring
  ebs_optimized           = var.ebs_optimized
  disable_api_termination = var.disable_api_termination

  user_data = var.user_data

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = var.imds_http_tokens
  }

  root_block_device {
    volume_type           = var.root_volume_type
    volume_size           = each.value.root_volume_size_gb
    iops                  = var.root_iops
    throughput            = var.root_throughput
    encrypted             = var.root_encrypted
    kms_key_id            = var.root_kms_key_id
    delete_on_termination = var.root_delete_on_termination
  }

  dynamic "ebs_block_device" {
    for_each = var.ebs_block_devices
    content {
      device_name           = ebs_block_device.value.device_name
      volume_type           = ebs_block_device.value.volume_type
      volume_size           = ebs_block_device.value.volume_size_gb
      iops                  = ebs_block_device.value.iops
      throughput            = ebs_block_device.value.throughput
      encrypted             = ebs_block_device.value.encrypted
      kms_key_id            = ebs_block_device.value.kms_key_id
      delete_on_termination = ebs_block_device.value.delete_on_termination
    }
  }

  tags        = each.value.tags
  volume_tags = each.value.tags
}

