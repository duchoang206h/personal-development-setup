resource "aws_cloudwatch_log_group" "bootstrap" {
  name              = local.log_group_name
  retention_in_days = var.log_retention_days

  tags = local.common_tags
}

resource "aws_instance" "this" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.this.id]
  iam_instance_profile        = aws_iam_instance_profile.this.name
  associate_public_ip_address = true
  monitoring                  = false

  user_data = templatefile("${path.module}/../../bootstrap/cloud-init.yaml.tftpl", {
    aws_region             = var.aws_region
    bundle_bucket          = aws_s3_bucket.this.id
    bundle_key             = local.bootstrap_key
    entrypoint_key         = local.entrypoint_key
    log_group_name         = local.log_group_name
    bootstrap_sha256_param = local.bootstrap_sha256_param
    repos_param            = local.repos_param
    git_identity_param     = local.git_identity_param
    github_token_param     = local.github_token_param
    opencode_auth_param    = local.opencode_auth_param
    ready_marker           = local.ready_marker
    dev_user               = var.dev_user
    max_runtime_hours      = var.max_runtime_hours
    timezone               = var.timezone
    opencode_version       = var.opencode_version
    max_runtime_stop       = file("${path.module}/../../bootstrap/max-runtime-stop.sh")
    repos_json             = jsonencode(var.repos)
  })

  user_data_replace_on_change = false

  root_block_device {
    volume_size           = var.root_volume_gb
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-box"
  })

  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [
    aws_s3_object.bundle,
    aws_s3_object.entrypoint,
    aws_ssm_parameter.bootstrap_sha256,
    aws_ssm_parameter.repos,
    aws_ssm_parameter.git_identity,
    aws_iam_role_policy.instance,
    aws_iam_role_policy_attachment.ssm_core,
    aws_cloudwatch_log_group.bootstrap,
  ]
}
