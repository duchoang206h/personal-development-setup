resource "aws_s3_bucket" "this" {
  bucket        = "${local.name_prefix}-${var.aws_region}"
  force_destroy = true

  tags = local.common_tags
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    id     = "expire-bootstrap"
    status = "Enabled"

    filter {
      prefix = "bootstrap/"
    }

    expiration {
      days = 30
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }

  rule {
    id     = "expire-artifacts"
    status = "Enabled"

    filter {
      prefix = "artifacts/"
    }

    expiration {
      days = var.artifact_retention_days
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

data "archive_file" "bootstrap" {
  type        = "zip"
  source_dir  = "${path.module}/../../.."
  output_path = "${path.module}/.terraform/bootstrap.zip"

  excludes = [
    ".git",
    ".git/**",
    ".serena",
    ".serena/**",
    ".terraform",
    ".terraform/**",
    "infra/terraform/aws/.terraform",
    "infra/terraform/aws/.terraform/**",
    "infra/terraform/aws/backend.hcl",
    "infra/terraform/aws/terraform.tfvars",
    "infra/terraform/aws/*.tfstate",
    "infra/terraform/aws/*.tfstate.*",
    "node_modules",
    "node_modules/**",
    "dist",
    "dist/**",
  ]
}

resource "aws_s3_object" "entrypoint" {
  bucket       = aws_s3_bucket.this.id
  key          = local.entrypoint_key
  source       = "${path.module}/../../bootstrap/entrypoint.sh"
  etag         = filemd5("${path.module}/../../bootstrap/entrypoint.sh")
  content_type = "text/x-shellscript"

  tags = local.common_tags
}

resource "aws_s3_object" "bundle" {
  bucket       = aws_s3_bucket.this.id
  key          = local.bootstrap_key
  source       = data.archive_file.bootstrap.output_path
  etag         = data.archive_file.bootstrap.output_md5
  content_type = "application/zip"

  tags = local.common_tags
}

resource "aws_ssm_parameter" "bootstrap_sha256" {
  name  = local.bootstrap_sha256_param
  type  = "String"
  value = filesha256(data.archive_file.bootstrap.output_path)

  tags = local.common_tags
}

resource "aws_ssm_parameter" "repos" {
  name  = local.repos_param
  type  = "String"
  value = jsonencode(var.repos)

  tags = local.common_tags
}

resource "aws_ssm_parameter" "git_identity" {
  name = local.git_identity_param
  type = "String"
  value = jsonencode({
    name  = var.git_user_name
    email = var.git_user_email
  })

  tags = local.common_tags
}
