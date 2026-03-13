# ── Data sources ──────────────────────────────────────────────────────────────

data "aws_region" "current" {}

# ── Locals ────────────────────────────────────────────────────────────────────

locals {
  # ── Resolved resource names ──────────────────────────────────────────────
  names = {
    service        = coalesce(var.names.service,        var.name)
    task_family    = coalesce(var.names.task_family,    var.name)
    execution_role = coalesce(var.names.execution_role, "${var.name}-ecs-execution")
    task_role      = coalesce(var.names.task_role,      "${var.name}-ecs-task")
    log_group      = coalesce(var.names.log_group,      "/ecs/${var.name}")
    target_group   = coalesce(var.names.target_group,   var.name)
    tasks_sg       = coalesce(var.names.tasks_sg,       "${var.name}-ecs-tasks")
  }

  # ── Container definition ─────────────────────────────────────────────────
  container_definition = [
    {
      name      = var.name # The container name is always var.name (used in load_balancer block).
      image     = var.image
      essential = true

      portMappings = [
        {
          containerPort = var.container_port
          protocol      = "tcp"
        }
      ]

      environment = var.environment
      secrets     = var.secrets

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.this.name
          "awslogs-region"        = data.aws_region.current.name
          "awslogs-stream-prefix" = "ecs"
        }
      }
    }
  ]
}

# ── Name length guardrail ─────────────────────────────────────────────────────
# Target group names have a hard 32-character AWS limit.

check "target_group_name_length" {
  assert {
    condition     = length(local.names.target_group) <= 32
    error_message = "Resolved target group name '${local.names.target_group}' is ${length(local.names.target_group)} characters — AWS limit is 32. Set names.target_group to a shorter value."
  }
}

# ── CloudWatch Log Group ──────────────────────────────────────────────────────

resource "aws_cloudwatch_log_group" "this" {
  name              = local.names.log_group
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

# ── ECS Task Definition ───────────────────────────────────────────────────────

resource "aws_ecs_task_definition" "this" {
  family = local.names.task_family

  # awsvpc gives each task its own ENI — required for Fargate and enables
  # fine-grained security group control per task.
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]

  cpu    = var.cpu
  memory = var.memory

  execution_role_arn = aws_iam_role.execution.arn
  task_role_arn      = aws_iam_role.task.arn

  container_definitions = jsonencode(local.container_definition)

  tags = var.tags
}

# ── ECS Service ───────────────────────────────────────────────────────────────

resource "aws_ecs_service" "this" {
  name            = local.names.service
  cluster         = var.cluster_arn
  task_definition = aws_ecs_task_definition.this.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  # Give slow-starting containers time before ALB health checks can mark them
  # unhealthy and trigger a rollback.
  health_check_grace_period_seconds = var.health_check_grace_period_seconds

  network_configuration {
    subnets          = var.subnet_ids
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = var.assign_public_ip
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.this.arn
    container_name   = var.name # Must match the container name in the task definition.
    container_port   = var.container_port
  }

  # Ensure the listener rule exists before the service tries to register with it.
  depends_on = [aws_lb_listener_rule.this, aws_iam_role_policy_attachment.execution]

  # Trigger a new deployment automatically whenever Terraform applies a change
  # (e.g. a new task definition revision), without needing an external
  # force-deployment step.
  force_new_deployment = true

  # Ignore task_definition changes so CI/CD pipelines can deploy new image
  # revisions without Terraform reverting them on the next plan/apply.
  # To redeploy via Terraform instead, remove this block and update var.image.
  lifecycle {
    ignore_changes = [task_definition]
  }

  tags = var.tags
}
