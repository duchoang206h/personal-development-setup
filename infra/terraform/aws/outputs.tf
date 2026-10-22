output "instance_id" {
  description = "EC2 instance ID used by scripts/cloud-agent."
  value       = aws_instance.this.id
}

output "aws_region" {
  description = "AWS region for CLI calls."
  value       = var.aws_region
}

output "log_group_name" {
  description = "CloudWatch log group for bootstrap logs."
  value       = aws_cloudwatch_log_group.bootstrap.name
}

output "artifact_bucket" {
  description = "S3 bucket for morning artifacts."
  value       = aws_s3_bucket.this.id
}

output "bootstrap_bucket" {
  description = "S3 bucket that holds the bootstrap bundle."
  value       = aws_s3_bucket.this.id
}

output "ssm_parameter_prefix" {
  description = "SSM parameter prefix reserved for this box."
  value       = local.ssm_prefix
}

output "dev_user" {
  description = "Linux user that owns the agent workspace."
  value       = var.dev_user
}

output "stop_schedule_name" {
  description = "EventBridge Scheduler schedule that stops the instance."
  value       = aws_scheduler_schedule.stop.name
}

output "budget_name" {
  description = "AWS Budget that tracks account spend."
  value       = aws_budgets_budget.this.name
}
