resource "aws_eip" "node" {
  for_each = local.eip_nodes

  domain = "vpc"

  # Allocate EIP only after instance exists; prevents orphan EIPs when instance creation fails early.
  depends_on = [aws_instance.node]

  tags = merge(
    var.tags,
    {
      Name = "${each.key}-eip"
    }
  )
}

resource "aws_eip_association" "node" {
  for_each = aws_eip.node

  instance_id   = aws_instance.node[each.key].id
  allocation_id = each.value.allocation_id
}
