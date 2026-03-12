# ── Target Group ──────────────────────────────────────────────────────────────
# target_type = "ip" is required when the ECS service uses awsvpc networking
# because each task gets its own IP address rather than sharing the host's.

resource "aws_lb_target_group" "this" {
  name     = local.names.target_group
  port     = var.container_port
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  target_type = "ip"

  # Lower deregistration_delay speeds up rolling deploys — old tasks drain
  # faster so new tasks can receive traffic sooner.
  deregistration_delay = var.deregistration_delay

  health_check {
    enabled             = true
    path                = var.health_check_path
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  # Recreate before destroy so the listener rule is never left without a valid
  # target group during a replacement (e.g., when port or protocol changes).
  lifecycle {
    create_before_destroy = true
  }

  tags = var.tags
}

# ── Listener Rule ─────────────────────────────────────────────────────────────
# Attaches a routing rule to the existing ALB listener. Traffic matching the
# supplied host headers and/or path patterns is forwarded to this service's
# target group. At least one condition block must be provided.

resource "aws_lb_listener_rule" "this" {
  listener_arn = var.listener_arn
  priority     = var.listener_rule_priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }

  dynamic "condition" {
    for_each = var.listener_rule_host_headers != null ? [var.listener_rule_host_headers] : []
    content {
      host_header {
        values = condition.value
      }
    }
  }

  dynamic "condition" {
    for_each = var.listener_rule_path_patterns != null ? [var.listener_rule_path_patterns] : []
    content {
      path_pattern {
        values = condition.value
      }
    }
  }

  tags = var.tags

  lifecycle {
    precondition {
      condition     = var.listener_rule_host_headers != null || var.listener_rule_path_patterns != null
      error_message = "At least one of listener_rule_host_headers or listener_rule_path_patterns must be set."
    }
  }
}
