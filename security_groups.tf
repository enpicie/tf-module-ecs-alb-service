# Security groups are defined without inline ingress/egress blocks to break the
# Terraform dependency cycle that arises when the ALB SG references the tasks SG
# and vice versa. Rules are managed as separate aws_security_group_rule resources.

# ── ECS Tasks Security Group ──────────────────────────────────────────────────

resource "aws_security_group" "ecs_tasks" {
  name        = local.names.tasks_sg
  description = "Controls access to ${local.names.service} ECS tasks"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = local.names.tasks_sg })
}

# Tasks only accept inbound traffic from the ALB security group.
resource "aws_security_group_rule" "tasks_ingress_from_alb" {
  type                     = "ingress"
  description              = "Container port traffic from ALB only"
  from_port                = var.container_port
  to_port                  = var.container_port
  protocol                 = "tcp"
  source_security_group_id = var.alb_security_group_id
  security_group_id        = aws_security_group.ecs_tasks.id
}

# Allow all outbound so tasks can reach:
#   • ECR (image pulls via NAT GW)
#   • CloudWatch Logs
#   • Secrets Manager / SSM Parameter Store
#   • Any downstream APIs the application calls
resource "aws_security_group_rule" "tasks_egress_all" {
  type              = "egress"
  description       = "Unrestricted outbound"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.ecs_tasks.id
}
