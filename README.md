# tf-module-ecs-alb-api-service

Reusable Terraform module for deploying a containerized API service on AWS ECS Fargate and hooking it into an existing shared ALB and ECS cluster. Designed for accounts where core networking infrastructure (VPC, ALB, ECS cluster) is managed centrally and individual services are deployed on top of it.

## Architecture

```
Core infrastructure (pre-existing, not managed by this module)
├── VPC  (private subnets + NAT Gateway)
├── ECS Cluster
└── Internal ALB
    └── HTTP / HTTPS Listener
        │
        │  ← this module attaches here
        ▼
        Listener Rule  (host header and/or path pattern)
        └── Target Group  (IP type, Fargate tasks)
            └── ECS Service  (Fargate, awsvpc)
                └── Container  (your Docker image)
                    └── CloudWatch Log Group
```

Resources created by this module per service: ALB listener rule, target group, ECS service, ECS task definition, IAM execution role, IAM task role, ECS tasks security group, CloudWatch log group.

## Prerequisites

- A VPC with **private subnets** that have outbound internet access via a NAT Gateway (needed for ECR image pulls and CloudWatch Logs).
- An **existing ECS cluster** to deploy into.
- An **existing ALB** with an HTTP or HTTPS listener. This module attaches a listener rule to that listener — it does not create the ALB or the listener.
- The **security group ID** attached to the existing ALB, so the tasks security group can allow inbound traffic from it.
- An **ECR repository** with your built Docker image. The image must expose the container port and respond `HTTP 200` at the health check path.
- Terraform >= 1.5.0.

## Hooking into your core infrastructure

The three inputs that connect this module to your existing infrastructure are:

| Input | What to pass |
|-------|-------------|
| `cluster_arn` | ARN of the existing ECS cluster |
| `listener_arn` | ARN of the existing ALB listener (HTTP or HTTPS) |
| `alb_security_group_id` | Security group ID attached to the existing ALB |

You also need at least one routing condition so the ALB knows which requests to send to this service's target group.

### Routing by hostname

Use this when each service has its own DNS name pointing at the shared ALB (common with Route 53 weighted or alias records).

```hcl
module "vapor_api" {
  source = "path/to/tf-module-ecs-alb-api-service"

  name       = "vapor-api"
  image      = "123456789012.dkr.ecr.us-east-1.amazonaws.com/vapor-api:latest"
  vpc_id     = var.vpc_id
  subnet_ids = var.private_subnet_ids

  cluster_arn           = var.ecs_cluster_arn
  listener_arn          = var.alb_listener_arn
  alb_security_group_id = var.alb_security_group_id

  listener_rule_host_headers = ["vapor-api.internal.example.com"]
}
```

### Routing by path prefix

Use this when all services share a single hostname and are differentiated by path.

```hcl
module "vapor_api" {
  source = "path/to/tf-module-ecs-alb-api-service"

  name       = "vapor-api"
  image      = "123456789012.dkr.ecr.us-east-1.amazonaws.com/vapor-api:latest"
  vpc_id     = var.vpc_id
  subnet_ids = var.private_subnet_ids

  cluster_arn           = var.ecs_cluster_arn
  listener_arn          = var.alb_listener_arn
  alb_security_group_id = var.alb_security_group_id

  listener_rule_path_patterns = ["/vapor-api/*"]
}
```

### Routing by both hostname and path

Both conditions can be set. The rule matches requests that satisfy **all** supplied conditions simultaneously.

```hcl
  listener_rule_host_headers  = ["api.internal.example.com"]
  listener_rule_path_patterns = ["/v2/*"]
```

### Multiple services on the same listener

When multiple services share a listener, assign each a distinct priority (1–50000, lower = evaluated first) to avoid conflicts.

```hcl
module "vapor_api" {
  # ...
  listener_rule_host_headers = ["vapor-api.internal.example.com"]
  listener_rule_priority     = 100
}

module "admin_api" {
  # ...
  listener_rule_host_headers = ["admin-api.internal.example.com"]
  listener_rule_priority     = 101
}
```

When `listener_rule_priority` is omitted, AWS assigns the next available priority automatically.

### Referencing core infra outputs

If your core infrastructure is a separate Terraform root module, pass its outputs directly:

```hcl
# Read the remote state from the core infra stack
data "terraform_remote_state" "core" {
  backend = "s3"
  config = {
    bucket = "my-tf-state"
    key    = "core/terraform.tfstate"
    region = "us-east-1"
  }
}

module "vapor_api" {
  source = "path/to/tf-module-ecs-alb-api-service"

  name       = "vapor-api"
  image      = "123456789012.dkr.ecr.us-east-1.amazonaws.com/vapor-api:latest"
  vpc_id     = data.terraform_remote_state.core.outputs.vpc_id
  subnet_ids = data.terraform_remote_state.core.outputs.private_subnet_ids

  cluster_arn           = data.terraform_remote_state.core.outputs.ecs_cluster_arn
  listener_arn          = data.terraform_remote_state.core.outputs.alb_listener_arn
  alb_security_group_id = data.terraform_remote_state.core.outputs.alb_security_group_id

  listener_rule_host_headers = ["vapor-api.internal.example.com"]
  listener_rule_priority     = 100
}
```

## Other usage

### With naming convention

All AWS resource names default to derivations of `var.name` but can be fully overridden via `var.names`. Define your convention once in the calling module and pass it down.

```hcl
locals {
  env     = "prod"
  team    = "platform"
  service = "vapor-api"
}

module "vapor_api" {
  source = "path/to/tf-module-ecs-alb-api-service"

  name       = local.service
  image      = "123456789012.dkr.ecr.us-east-1.amazonaws.com/vapor-api:latest"
  vpc_id     = var.vpc_id
  subnet_ids = var.private_subnet_ids

  cluster_arn           = var.ecs_cluster_arn
  listener_arn          = var.alb_listener_arn
  alb_security_group_id = var.alb_security_group_id

  listener_rule_host_headers = ["${local.service}.internal.example.com"]

  names = {
    service        = "${local.env}-${local.team}-${local.service}"
    task_family    = "${local.env}-${local.team}-${local.service}"
    execution_role = "${local.env}-${local.team}-${local.service}-ecs-exec"
    task_role      = "${local.env}-${local.team}-${local.service}-ecs-task"
    log_group      = "/${local.env}/${local.team}/${local.service}"
    # Target group names have a 32-char AWS limit — keep this short
    target_group = "${local.env}-${local.service}"
    tasks_sg     = "${local.env}-${local.service}-tasks"
  }

  tags = {
    Environment = local.env
    Team        = local.team
    ManagedBy   = "terraform"
  }
}
```

### With secrets

```hcl
module "vapor_api" {
  source = "path/to/tf-module-ecs-alb-api-service"

  # ... required inputs ...

  secrets = [
    {
      name      = "DATABASE_URL"
      valueFrom = "arn:aws:secretsmanager:us-east-1:123456789012:secret:prod/vapor-api/db-url-AbCdEf"
    },
    {
      name      = "API_KEY"
      valueFrom = "arn:aws:ssm:us-east-1:123456789012:parameter/prod/vapor-api/api-key"
    }
  ]
}
```

The execution role is automatically granted `secretsmanager:GetSecretValue` and `ssm:GetParameters` scoped to only the exact ARNs listed.

### Adding app-level AWS permissions

The task role is created with no permissions. Attach policies to it from outside the module:

```hcl
resource "aws_iam_role_policy_attachment" "s3_read" {
  role       = module.vapor_api.task_role_name
  policy_arn = aws_iam_policy.s3_read.arn
}
```

## Inputs

### Required

| Name | Type | Description |
|------|------|-------------|
| `name` | `string` | Service identifier. Drives all derived resource names. Alphanumeric + hyphens, ≤ 50 chars. |
| `image` | `string` | Docker image URI (e.g., ECR URI with tag). |
| `vpc_id` | `string` | VPC to deploy into. |
| `subnet_ids` | `list(string)` | Private subnet IDs for ECS tasks. |
| `cluster_arn` | `string` | ARN of the existing ECS cluster to deploy into. |
| `listener_arn` | `string` | ARN of the existing ALB listener to attach a routing rule to. |
| `alb_security_group_id` | `string` | Security group ID of the existing ALB. Tasks accept inbound traffic from this SG on `container_port`. |

### Listener rule routing

At least one of the following must be set.

| Name | Type | Description |
|------|------|-------------|
| `listener_rule_host_headers` | `list(string)` | Host header values that trigger this rule (e.g., `["api.internal.example.com"]`). Wildcards `*` `?` supported. |
| `listener_rule_path_patterns` | `list(string)` | Path patterns that trigger this rule (e.g., `["/api/*"]`). Wildcards `*` `?` supported. |
| `listener_rule_priority` | `number` | Rule priority (1–50000). Required when multiple services share the same listener. Omit to let AWS assign automatically. |

### Name overrides

| Name | Default pattern | AWS limit |
|------|-----------------|-----------|
| `names.service` | `var.name` | — |
| `names.task_family` | `var.name` | — |
| `names.execution_role` | `${var.name}-ecs-execution` | 64 chars |
| `names.task_role` | `${var.name}-ecs-task` | 64 chars |
| `names.log_group` | `/ecs/${var.name}` | — |
| `names.target_group` | `var.name` | **32 chars** |
| `names.tasks_sg` | `${var.name}-ecs-tasks` | — |

A `check` block surfaces a clear error if the resolved target group name exceeds 32 characters.

### Optional

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `container_port` | `number` | `8080` | Port the container listens on. |
| `cpu` | `number` | `256` | Fargate CPU units (256 / 512 / 1024 / 2048 / 4096). |
| `memory` | `number` | `512` | Fargate memory in MiB. Must be compatible with `cpu`. |
| `desired_count` | `number` | `1` | Number of running tasks. |
| `health_check_path` | `string` | `"/health"` | ALB health check path. Must return HTTP 200. |
| `health_check_grace_period_seconds` | `number` | `30` | Seconds before health checks start after task launch. |
| `deregistration_delay` | `number` | `30` | Seconds ALB waits before deregistering a draining target. |
| `assign_public_ip` | `bool` | `false` | Assign a public IP to tasks. Only needed in public subnets without a NAT Gateway. |
| `environment` | `list(object)` | `[]` | Plain-text env vars: `[{ name, value }]`. |
| `secrets` | `list(object)` | `[]` | Secrets Manager / SSM secrets: `[{ name, valueFrom (ARN) }]`. |
| `log_retention_days` | `number` | `30` | CloudWatch log retention in days. |
| `tags` | `map(string)` | `{}` | Tags applied to all resources. |

## Outputs

| Name | Description |
|------|-------------|
| `listener_rule_arn` | ARN of the listener rule created for this service. |
| `target_group_arn` | Target group ARN. |
| `ecs_service_name` | ECS service name. |
| `ecs_task_definition_arn` | Latest registered task definition revision ARN. |
| `task_role_arn` | Task IAM role ARN — attach app-level policies here. |
| `task_role_name` | Task IAM role name — use with `aws_iam_role_policy_attachment`. |
| `execution_role_arn` | Execution IAM role ARN. |
| `security_group_ecs_tasks_id` | ECS tasks security group ID. |
| `log_group_name` | CloudWatch log group name. |
| `log_group_arn` | CloudWatch log group ARN. |

## Design notes

**Listener rule, not a listener.** This module attaches an `aws_lb_listener_rule` to an existing listener rather than managing the ALB or its listeners. This keeps the shared ALB lifecycle fully under core infrastructure control. Each service independently owns only the routing rule and target group it needs.

**ALB security group as an input.** Rather than creating an ALB security group, the module accepts `alb_security_group_id` and creates a single ingress rule on the tasks security group allowing traffic from that SG on `container_port`. This means you only need to ensure the existing ALB SG allows egress to your tasks — or that your ALB SG is permissive enough outbound (which shared ALB SGs typically are).

**Security group rules as separate resources.** Rules are defined as standalone `aws_security_group_rule` resources rather than inline blocks. This avoids the Terraform plan-time cycle that can arise when security groups reference each other.

**`lifecycle { ignore_changes = [task_definition] }` on the ECS service.** Terraform pins the service to the task definition revision it last wrote. Your CI/CD pipeline deploys new images by registering a new revision and updating the service independently. Without this block, the next `terraform apply` would revert those changes. To manage image updates through Terraform instead, remove this block and update `var.image`.

**Execution role vs. task role.** The execution role is assumed by the ECS agent to pull images and write logs — your application code never uses it. The task role is assumed by the running container for AWS API calls the application makes. They are kept separate so each has only the permissions it actually needs.

**CPU / memory compatibility.** Fargate enforces specific combinations. Common valid pairs: `256/512`, `512/1024`, `1024/2048`, `2048/4096`, `4096/8192`. See the [AWS documentation](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-cpu-memory-error.html) for the full matrix.
