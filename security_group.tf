resource "aws_security_group" "cluster" {
  count = var.create_security_group ? 1 : 0

  name        = var.security_group_name
  name_prefix = var.security_group_name == null ? var.security_group_name_prefix : null
  description = var.security_group_description
  vpc_id      = data.aws_subnet.selected[0].vpc_id

  tags = merge(
    var.tags,
    {
      Name = var.security_group_name == null ? "${var.security_group_name_prefix}sg" : var.security_group_name
    }
  )
}

resource "aws_security_group_rule" "cluster_ingress" {
  for_each = var.create_security_group ? { for idx, rule in var.security_group_ingress_rules : tostring(idx) => rule } : {}

  type              = "ingress"
  security_group_id = aws_security_group.cluster[0].id

  protocol                 = each.value.protocol
  from_port                = each.value.from_port
  to_port                  = each.value.to_port
  cidr_blocks              = length(each.value.cidr_blocks) > 0 ? each.value.cidr_blocks : null
  self                     = each.value.self
  source_security_group_id = each.value.source_security_group_id
  description              = each.value.description
}

resource "aws_security_group_rule" "cluster_egress" {
  for_each = var.create_security_group ? { for idx, rule in var.security_group_egress_rules : tostring(idx) => rule } : {}

  type              = "egress"
  security_group_id = aws_security_group.cluster[0].id

  protocol                 = each.value.protocol
  from_port                = each.value.from_port
  to_port                  = each.value.to_port
  cidr_blocks              = length(each.value.cidr_blocks) > 0 ? each.value.cidr_blocks : null
  self                     = each.value.self
  source_security_group_id = each.value.source_security_group_id
  description              = each.value.description
}
