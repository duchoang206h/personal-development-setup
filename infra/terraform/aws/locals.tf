data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  name_prefix = "${var.project_name}-${local.account_id}"
  ssm_prefix  = "/${var.project_name}"

  common_tags = {
    Project     = var.project_name
    ManagedBy   = "terraform"
    Environment = "personal"
  }

  bootstrap_key          = "bootstrap/development-setup.zip"
  entrypoint_key         = "bootstrap/entrypoint.sh"
  artifact_prefix        = "artifacts/"
  log_group_name         = "/aws/${var.project_name}/bootstrap"
  bootstrap_sha256_param = "${local.ssm_prefix}/bootstrap-sha256"
  repos_param            = "${local.ssm_prefix}/repos"
  git_identity_param     = "${local.ssm_prefix}/git-identity"
  github_token_param     = "${local.ssm_prefix}/github-token"
  opencode_auth_param    = "${local.ssm_prefix}/opencode-auth"
  ready_marker           = "/var/lib/cloud-agent/ready"
}
