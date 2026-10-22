#!/usr/bin/env bash
# Create the S3 bucket for Terraform state and write backend.hcl.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "$ROOT/scripts/lib.sh"

TFVARS="$ROOT/infra/terraform/aws/terraform.tfvars"
REGION="${CLOUD_AGENT_AWS_REGION:-}"
if [ -z "$REGION" ] && [ -r "$TFVARS" ]; then
  REGION="$(sed -n 's/^[[:space:]]*aws_region[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$TFVARS" | head -n 1)"
fi
REGION="${REGION:-${AWS_REGION:-ap-southeast-1}}"
BACKEND_FILE="$ROOT/infra/terraform/aws/backend.hcl"
DRY_RUN="${CLOUD_AGENT_DRY_RUN:-0}"

usage() {
  cat <<'EOF'
usage: scripts/init-state.sh

Creates a versioned, encrypted S3 bucket for Terraform state and writes
infra/terraform/aws/backend.hcl. Requires AWS CLI v2 and AWS credentials.

Environment:
  CLOUD_AGENT_AWS_REGION   default ap-southeast-1
  CLOUD_AGENT_STATE_BUCKET override the generated bucket name
  CLOUD_AGENT_DRY_RUN=1    print actions without calling AWS
EOF
}

case "${1:-}" in
  -h|--help)
    usage
    exit 0
    ;;
esac

if [ "$DRY_RUN" = "1" ]; then
  printf '+ aws sts get-caller-identity --query Account --output text\n'
  printf '+ aws s3api head-bucket --bucket cloud-agent-tfstate-<account>-%s --region %s\n' "$REGION" "$REGION"
  printf '+ aws s3api create-bucket --bucket cloud-agent-tfstate-<account>-%s --region %s --create-bucket-configuration LocationConstraint=%s\n' "$REGION" "$REGION" "$REGION"
  printf '+ aws s3api put-bucket-versioning --bucket cloud-agent-tfstate-<account>-%s --versioning-configuration Status=Enabled\n' "$REGION"
  printf '+ write %s\n' "$BACKEND_FILE"
  exit 0
fi

require aws
export AWS_REGION="$REGION"

account="$(aws sts get-caller-identity --query Account --output text)"
bucket="${CLOUD_AGENT_STATE_BUCKET:-cloud-agent-tfstate-${account}-${REGION}}"

if aws s3api head-bucket --bucket "$bucket" --region "$REGION" 2>/dev/null; then
  log "Using existing state bucket: $bucket"
else
  log "Creating state bucket: $bucket"
  if [ "$REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$bucket" --region "$REGION"
  else
    aws s3api create-bucket \
      --bucket "$bucket" \
      --region "$REGION" \
      --create-bucket-configuration "LocationConstraint=$REGION"
  fi
fi

aws s3api put-bucket-versioning \
  --bucket "$bucket" \
  --versioning-configuration Status=Enabled \
  --region "$REGION"
aws s3api put-bucket-encryption \
  --bucket "$bucket" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' \
  --region "$REGION"
aws s3api put-public-access-block \
  --bucket "$bucket" \
  --public-access-block-configuration '{"BlockPublicAcls":true,"IgnorePublicAcls":true,"BlockPublicPolicy":true,"RestrictPublicBuckets":true}' \
  --region "$REGION"
aws s3api put-bucket-ownership-controls \
  --bucket "$bucket" \
  --ownership-controls '{"Rules":[{"ObjectOwnership":"BucketOwnerEnforced"}]}' \
  --region "$REGION"

cat > "$BACKEND_FILE" <<EOF
bucket       = "$bucket"
key          = "cloud-agent/terraform.tfstate"
region       = "$REGION"
encrypt      = true
use_lockfile = true
EOF
chmod 600 "$BACKEND_FILE"
log "Wrote $BACKEND_FILE"
