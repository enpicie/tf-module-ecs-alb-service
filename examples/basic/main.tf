# ── Example: Vapor API on a shared ALB + ECS cluster ─────────────────────────
# Prerequisites in your AWS account (typically managed in core infra):
#   • A VPC with private subnets that have outbound internet access via a NAT
#     Gateway (needed for ECR image pulls and CloudWatch Logs).
#   • An existing ECS cluster.
#   • An existing internal ALB with an HTTP or HTTPS listener.
#   • The security group ID attached to that ALB.
#   • An ECR repository containing your built Docker image.

locals {
  env     = "prod"
  team    = "platform"
  service = "vapor-api"
}

module "vapor_api" {
  source = "../.."

  # ── Required ────────────────────────────────────────────────────────────
  name       = local.service
  image      = "123456789012.dkr.ecr.us-east-1.amazonaws.com/vapor-api:latest"
  vpc_id     = "vpc-0abc123def456789a"
  subnet_ids = ["subnet-0abc123def456789a", "subnet-0abc123def456789b"]

  # ── Existing core infrastructure ─────────────────────────────────────────
  cluster_arn           = "arn:aws:ecs:us-east-1:123456789012:cluster/core-cluster"
  listener_arn          = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/core-alb/abc123/def456"
  alb_security_group_id = "sg-0abc123def456789a"

  # ── Routing: at least one of host headers or path patterns is required ───
  # Route by hostname (e.g., when each service has its own DNS entry):
  listener_rule_host_headers = ["vapor-api.internal.example.com"]

  # Route by path prefix (e.g., when all services share a hostname):
  # listener_rule_path_patterns = ["/vapor-api/*"]

  # Set a priority when you have multiple rules on the same listener.
  # When omitted, AWS assigns the next available priority.
  # listener_rule_priority = 100

  # ── Name standardization ─────────────────────────────────────────────────
  names = {
    service        = "${local.env}-${local.team}-${local.service}"
    task_family    = "${local.env}-${local.team}-${local.service}"
    execution_role = "${local.env}-${local.team}-${local.service}-ecs-exec"
    task_role      = "${local.env}-${local.team}-${local.service}-ecs-task"
    log_group      = "/${local.env}/${local.team}/${local.service}"
    # Target group names have a 32-char AWS limit — keep these short.
    target_group = "${local.env}-${local.service}"
    tasks_sg     = "${local.env}-${local.service}-tasks"
  }

  # ── Optional overrides (showing defaults for clarity) ────────────────────
  # container_port                    = 8080   # Vapor default
  # health_check_path                 = "/health"
  # cpu                               = 256
  # memory                            = 512
  # desired_count                     = 1
  # health_check_grace_period_seconds = 30
  # deregistration_delay              = 30
  # log_retention_days                = 30

  # ── Secrets Manager example ───────────────────────────────────────────────
  # secrets = [
  #   {
  #     name      = "DATABASE_URL"
  #     valueFrom = "arn:aws:secretsmanager:us-east-1:123456789012:secret:prod/vapor-api/db-url-AbCdEf"
  #   }
  # ]

  tags = {
    Project     = local.service
    Environment = local.env
    Team        = local.team
    ManagedBy   = "terraform"
  }
}

# ── Outputs ───────────────────────────────────────────────────────────────────

output "listener_rule_arn" {
  description = "ARN of the listener rule routing traffic to this service."
  value       = module.vapor_api.listener_rule_arn
}

output "log_group" {
  description = "CloudWatch log group for container output."
  value       = module.vapor_api.log_group_name
}

# ── Deploying a second service is a single module block ───────────────────────
# module "admin_api" {
#   source = "../.."
#
#   name                  = "admin-api"
#   image                 = "123456789012.dkr.ecr.us-east-1.amazonaws.com/admin-api:latest"
#   vpc_id                = "vpc-0abc123def456789a"
#   subnet_ids            = ["subnet-0abc123def456789a", "subnet-0abc123def456789b"]
#   cluster_arn           = "arn:aws:ecs:us-east-1:123456789012:cluster/core-cluster"
#   listener_arn          = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/core-alb/abc123/def456"
#   alb_security_group_id = "sg-0abc123def456789a"
#
#   listener_rule_host_headers = ["admin-api.internal.example.com"]
#   listener_rule_priority     = 101
# }

# ── Attaching app-level AWS permissions to the task role ──────────────────────
# resource "aws_iam_role_policy_attachment" "vapor_api_s3" {
#   role       = module.vapor_api.task_role_name
#   policy_arn = aws_iam_policy.s3_read.arn
# }
