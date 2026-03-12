# ── Required ──────────────────────────────────────────────────────────────────

variable "name" {
  description = <<-EOT
    Service identifier. Drives every derived resource name (e.g., ECS service,
    IAM roles, security groups). Keep it short and meaningful — individual names
    can be fully overridden via the `names` variable.

    Constraints: alphanumeric + hyphens, ≤ 50 characters.
  EOT
  type        = string

  validation {
    condition     = length(var.name) <= 50 && can(regex("^[a-zA-Z0-9-]+$", var.name))
    error_message = "name must be ≤ 50 characters and contain only alphanumeric characters and hyphens."
  }
}

variable "image" {
  description = "Docker image URI for the container (e.g., 123456789012.dkr.ecr.us-east-1.amazonaws.com/my-app:latest)."
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC to deploy into."
  type        = string
}

variable "subnet_ids" {
  description = "Subnet IDs for the ECS tasks. For an internal service these should be private subnets with outbound internet access via a NAT Gateway."
  type        = list(string)
}

variable "cluster_arn" {
  description = "ARN of the existing ECS cluster to deploy into."
  type        = string
}

variable "listener_arn" {
  description = "ARN of the existing ALB listener (HTTP or HTTPS) to attach a routing rule to."
  type        = string
}

variable "alb_security_group_id" {
  description = "Security group ID of the existing ALB. Tasks will accept inbound traffic from this security group on container_port."
  type        = string
}

# ── Listener rule routing ─────────────────────────────────────────────────────
# At least one of listener_rule_host_headers or listener_rule_path_patterns
# must be set. Both can be set — the rule will match requests that satisfy ALL
# supplied conditions simultaneously.

variable "listener_rule_priority" {
  description = "Priority for the ALB listener rule (1–50000). Lower numbers are evaluated first. When null, AWS assigns the next available priority."
  type        = number
  default     = null
}

variable "listener_rule_host_headers" {
  description = "Host header values that trigger this rule (e.g., [\"api.internal.example.com\"]). Case-insensitive. Wildcards (* ?) supported."
  type        = list(string)
  default     = null
}

variable "listener_rule_path_patterns" {
  description = "Path patterns that trigger this rule (e.g., [\"/api/*\"]). Case-sensitive. Wildcards (* ?) supported."
  type        = list(string)
  default     = null
}

# ── Name overrides ────────────────────────────────────────────────────────────

variable "names" {
  description = "Per-resource name overrides. Unset fields default to a value derived from var.name."
  type = object({
    # ECS
    service      = optional(string) # default: var.name
    task_family  = optional(string) # default: var.name
    # IAM  (AWS limit: 64 chars)
    execution_role = optional(string) # default: "${var.name}-ecs-execution"
    task_role      = optional(string) # default: "${var.name}-ecs-task"
    # CloudWatch Logs
    log_group = optional(string) # default: "/ecs/${var.name}"
    # Target Group  (AWS limit: 32 chars)
    target_group = optional(string) # default: var.name
    # Security Group
    tasks_sg = optional(string) # default: "${var.name}-ecs-tasks"
  })
  default = {}
}

# ── Container configuration ───────────────────────────────────────────────────

variable "container_port" {
  description = "Port the container listens on. Vapor defaults to 8080."
  type        = number
  default     = 8080
}

variable "cpu" {
  description = "CPU units for the Fargate task. Valid values: 256, 512, 1024, 2048, 4096."
  type        = number
  default     = 256
}

variable "memory" {
  description = "Memory (MiB) for the Fargate task. Must be compatible with the chosen cpu value."
  type        = number
  default     = 512
}

variable "environment" {
  description = "Plain-text environment variables injected into the container."
  type = list(object({
    name  = string
    value = string
  }))
  default = []
}

variable "secrets" {
  description = "Secrets from AWS Secrets Manager or SSM Parameter Store injected as environment variables. valueFrom must be the full resource ARN."
  type = list(object({
    name      = string
    valueFrom = string
  }))
  default = []
}

# ── Service configuration ─────────────────────────────────────────────────────

variable "desired_count" {
  description = "Desired number of running tasks."
  type        = number
  default     = 1
}

variable "health_check_path" {
  description = "HTTP path the ALB uses for health checks."
  type        = string
  default     = "/health"
}

variable "health_check_grace_period_seconds" {
  description = "Seconds ECS waits after a task starts before ALB health checks begin. Increase for slow-starting apps."
  type        = number
  default     = 30
}

variable "deregistration_delay" {
  description = "Seconds the ALB waits before deregistering a draining target. Lower values speed up rolling deploys."
  type        = number
  default     = 30
}

variable "assign_public_ip" {
  description = "Assign a public IP to ECS tasks. Set to true when tasks are in public subnets and you have no NAT Gateway."
  type        = bool
  default     = false
}

# ── Misc ──────────────────────────────────────────────────────────────────────

variable "log_retention_days" {
  description = "Number of days to retain CloudWatch logs."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags applied to every resource created by this module."
  type        = map(string)
  default     = {}
}
