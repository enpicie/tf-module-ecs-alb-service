# ── ALB ───────────────────────────────────────────────────────────────────────

output "target_group_arn" {
  description = "ARN of the ALB target group."
  value       = aws_lb_target_group.this.arn
}

output "listener_rule_arn" {
  description = "ARN of the ALB listener rule created for this service."
  value       = aws_lb_listener_rule.this.arn
}

# ── ECS ───────────────────────────────────────────────────────────────────────

output "ecs_service_name" {
  description = "Name of the ECS service."
  value       = aws_ecs_service.this.name
}

output "ecs_task_definition_arn" {
  description = "ARN of the latest registered task definition revision."
  value       = aws_ecs_task_definition.this.arn
}

# ── IAM ───────────────────────────────────────────────────────────────────────

output "task_role_arn" {
  description = "ARN of the ECS task IAM role. Attach additional policies here for app-level AWS API access."
  value       = aws_iam_role.task.arn
}

output "task_role_name" {
  description = "Name of the ECS task IAM role. Convenient for aws_iam_role_policy_attachment resources in the caller."
  value       = aws_iam_role.task.name
}

output "execution_role_arn" {
  description = "ARN of the ECS task execution role."
  value       = aws_iam_role.execution.arn
}

# ── Networking ────────────────────────────────────────────────────────────────

output "security_group_ecs_tasks_id" {
  description = "Security group ID for ECS tasks. Attach additional ingress rules if tasks need to accept non-ALB traffic (e.g., internal gRPC)."
  value       = aws_security_group.ecs_tasks.id
}

# ── Observability ─────────────────────────────────────────────────────────────

output "log_group_name" {
  description = "CloudWatch log group name for container stdout/stderr."
  value       = aws_cloudwatch_log_group.this.name
}

output "log_group_arn" {
  description = "CloudWatch log group ARN. Useful for granting read access to other IAM principals (e.g., a log aggregation role)."
  value       = aws_cloudwatch_log_group.this.arn
}
