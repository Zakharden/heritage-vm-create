output "instance_ids" {
  description = "Map: node name -> instance id."
  value       = { for name, inst in aws_instance.node : name => inst.id }
}

output "private_ips" {
  description = "Map: node name -> private ip."
  value       = { for name, inst in aws_instance.node : name => inst.private_ip }
}

output "public_ips" {
  description = "Map: node name -> public ip (if assigned)."
  value       = { for name, inst in aws_instance.node : name => inst.public_ip }
}

output "eip_public_ips" {
  description = "Map: node name -> Elastic IP (only nodes with attach_eip=true)."
  value       = { for name, eip in aws_eip.node : name => eip.public_ip }
}

output "eip_allocation_ids" {
  description = "Map: node name -> Elastic IP allocation id (only nodes with attach_eip=true)."
  value       = { for name, eip in aws_eip.node : name => eip.allocation_id }
}

output "security_group_id" {
  description = "Created security group id (if create_security_group=true)."
  value       = var.create_security_group ? aws_security_group.cluster[0].id : null
}

output "effective_security_group_ids" {
  description = "Security group ids attached to instances (created SG + additional vpc_security_group_ids)."
  value       = local.vm_security_group_ids
}

