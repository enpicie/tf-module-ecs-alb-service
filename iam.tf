# ── Shared assume-role policy ─────────────────────────────────────────────────

data "aws_iam_policy_document" "ecs_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# ── Task Execution Role ───────────────────────────────────────────────────────
# Assumed by the ECS agent (not the container itself) to:
#   • Pull the Docker image from ECR
#   • Write container logs to CloudWatch
#   • Fetch secrets from Secrets Manager / SSM Parameter Store (if var.secrets is set)
#
# This is NOT the application's runtime identity — see the Task Role below.

resource "aws_iam_role" "execution" {
  name               = local.names.execution_role
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
  tags               = var.tags
}

# AWS-managed policy covering ECR pull + CloudWatch Logs write.
resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Conditionally grant secrets access scoped to only the exact ARNs listed in
# var.secrets — least-privilege, no wildcards.
resource "aws_iam_role_policy" "execution_secrets" {
  count = length(var.secrets) > 0 ? 1 : 0

  name = "${local.names.execution_role}-secrets"
  role = aws_iam_role.execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "ssm:GetParameters"
        ]
        Resource = [for s in var.secrets : s.valueFrom]
      }
    ]
  })
}

# ── Task Role ─────────────────────────────────────────────────────────────────
# Assumed by the running container process. Created with no permissions —
# attach only what the application actually needs (S3, SQS, DynamoDB, etc.).
#
# The task_role_arn and task_role_name outputs expose this role so callers can
# attach policies without touching this module:
#
#   resource "aws_iam_role_policy_attachment" "s3_read" {
#     role       = module.vapor_api.task_role_name
#     policy_arn = aws_iam_policy.s3_read.arn
#   }

resource "aws_iam_role" "task" {
  name               = local.names.task_role
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
  tags               = var.tags
}
