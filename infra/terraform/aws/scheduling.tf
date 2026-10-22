resource "aws_scheduler_schedule" "stop" {
  name                         = "${local.name_prefix}-stop"
  description                  = "Stop the cloud coding box every day at the configured local hour"
  schedule_expression          = "cron(0 ${var.stop_hour} * * ? *)"
  schedule_expression_timezone = var.timezone

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:${local.partition}:scheduler:::aws-sdk:ec2:stopInstances"
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ InstanceIds = [aws_instance.this.id] })
  }

  depends_on = [aws_iam_role_policy.scheduler]
}
