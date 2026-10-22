variable "aws_region" {
  description = "AWS region for the cloud coding box."
  type        = string
  default     = "ap-southeast-1"
}

variable "project_name" {
  description = "Prefix for AWS resources."
  type        = string
  default     = "cloud-agent"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.project_name))
    error_message = "project_name must be 2-31 lowercase letters, digits, or hyphens and start with a letter."
  }
}

variable "instance_type" {
  description = "EC2 instance type. The default is ARM64 and fits the cost target."
  type        = string
  default     = "m7g.2xlarge"
}

variable "root_volume_gb" {
  description = "Encrypted root volume size in GiB."
  type        = number
  default     = 100

  validation {
    condition     = var.root_volume_gb >= 20
    error_message = "root_volume_gb must be at least 20."
  }
}

variable "max_runtime_hours" {
  description = "Maximum hours after boot before the instance stops itself."
  type        = number
  default     = 10

  validation {
    condition     = var.max_runtime_hours >= 1 && var.max_runtime_hours <= 24
    error_message = "max_runtime_hours must be between 1 and 24."
  }
}

variable "stop_hour" {
  description = "Local hour (0-23) when the daily stop schedule runs."
  type        = number
  default     = 7

  validation {
    condition     = var.stop_hour >= 0 && var.stop_hour <= 23
    error_message = "stop_hour must be between 0 and 23."
  }
}

variable "timezone" {
  description = "IANA timezone for the daily stop schedule."
  type        = string
  default     = "Asia/Ho_Chi_Minh"
}

variable "monthly_budget_usd" {
  description = "Monthly AWS account budget in USD."
  type        = number
  default     = 100

  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd must be greater than zero."
  }
}

variable "alert_email" {
  description = "Email for budget alerts. Leave empty to create the budget without notifications."
  type        = string
  default     = ""

  validation {
    condition     = var.alert_email == "" || can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be empty or a valid email address."
  }
}

variable "repos" {
  description = "Git URLs to clone into the personal firstmate projects directory. Keep empty to clone manually first."
  type        = list(string)
  default     = []
}

variable "dev_user" {
  description = "Linux user that owns the agent workspace."
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_-]{0,31}$", var.dev_user))
    error_message = "dev_user must be a valid lowercase Linux user name."
  }
}

variable "git_user_name" {
  description = "Optional git author name for the cloud workspace."
  type        = string
  default     = ""
}

variable "git_user_email" {
  description = "Optional git author email for the cloud workspace."
  type        = string
  default     = ""
}

variable "opencode_version" {
  description = "OpenCode 2 version installed on the box."
  type        = string
  default     = "2.1.2"
}

variable "vpc_cidr" {
  description = "CIDR for the dedicated VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR for the public subnet."
  type        = string
  default     = "10.42.1.0/24"
}

variable "log_retention_days" {
  description = "CloudWatch bootstrap log retention in days."
  type        = number
  default     = 14

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_days)
    error_message = "log_retention_days must be a CloudWatch-supported retention value."
  }
}

variable "artifact_retention_days" {
  description = "Days to keep morning artifacts in S3."
  type        = number
  default     = 30

  validation {
    condition     = var.artifact_retention_days >= 1
    error_message = "artifact_retention_days must be at least 1."
  }
}
