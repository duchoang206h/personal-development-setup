#!/usr/bin/env bash
# Stop this instance after the configured maximum runtime. Installed by cloud-init.
set -euo pipefail

# shellcheck disable=SC1091
. /etc/cloud-agent/env

token="$(curl -fsS -X PUT \
  -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' \
  http://169.254.169.254/latest/api/token)"
instance_id="$(curl -fsS \
  -H "X-aws-ec2-metadata-token: $token" \
  http://169.254.169.254/latest/meta-data/instance-id)"

aws ec2 stop-instances --instance-ids "$instance_id" --region "$AWS_REGION"
