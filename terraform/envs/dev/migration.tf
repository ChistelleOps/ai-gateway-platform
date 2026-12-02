# Day 10: let the k3s server reach the Swarm server during the migration.
# Remove after Swarm is decommissioned.
resource "aws_vpc_security_group_ingress_rule" "k3s_to_swarm" {
  for_each = toset(["4000", "3080"])

  security_group_id            = module.lab_server.security_group_id
  referenced_security_group_id = module.k3s_server.security_group_id
  ip_protocol                  = "tcp"
  from_port                    = tonumber(each.value)
  to_port                      = tonumber(each.value)
  description                  = "k3s front door to Swarm (migration)"
}
