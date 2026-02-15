locals {
  vm_security_group_ids = var.create_security_group ? concat([aws_security_group.cluster[0].id], var.vpc_security_group_ids) : var.vpc_security_group_ids

  # Expanded node config: merge per-node overrides with the selected flavor template.
  nodes = {
    for name, node in var.nodes :
    name => {
      role   = node.role
      flavor = node.flavor

      instance_type               = coalesce(try(node.instance_type, null), var.flavors[node.flavor].instance_type)
      root_volume_size_gb         = coalesce(try(node.root_volume_size_gb, null), var.flavors[node.flavor].root_volume_size_gb)
      attach_eip                  = try(node.attach_eip, false)
      private_ip                  = try(node.private_ip, null)
      associate_public_ip_address = coalesce(try(node.associate_public_ip_address, null), var.associate_public_ip_address)

      tags = merge(
        var.tags,
        try(node.tags, {}),
        {
          Name   = name
          Role   = node.role
          Flavor = node.flavor
        }
      )
    }
  }

  eip_nodes = { for name, node in local.nodes : name => node if node.attach_eip }
}
