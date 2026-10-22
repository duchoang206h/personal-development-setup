terraform {
  # Configure with:
  #   terraform init -backend-config=backend.hcl
  # scripts/init-state.sh writes backend.hcl and creates the bucket.
  backend "s3" {}
}
