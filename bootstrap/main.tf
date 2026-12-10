# One-time: the remote-state bucket every other stack uses. Its own state stays local
# (re-creatable from this file); on Floci it is rebuilt on every `make rebuild`.
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

provider "aws" {
  region                      = var.region
  access_key                  = local.access_key.shared
  secret_key                  = local.secret_key
  skip_credentials_validation = local.floci
  skip_metadata_api_check     = local.floci
  skip_requesting_account_id  = local.floci
  s3_use_path_style           = local.floci
  dynamic "assume_role" {
    for_each = local.floci ? [] : [local.role_arn.shared]
    content {
      role_arn = assume_role.value
    }
  }
  default_tags {
    tags = merge(local.base_tags, { stack = "bootstrap" })
  }
}

locals {
  bucket = local.floci ? "acme-tfstate" : "acme-tfstate-${var.account_ids.shared}"
}

resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_18:access logs would need a log bucket that itself needs logs; CloudTrail data events cover audit
  #checkov:skip=CKV_AWS_144:cross-region replication is part of the DR tier for prod, not this dev slice
  #checkov:skip=CKV2_AWS_62:no consumer for object events on this bucket
  bucket = local.bucket
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

output "state_bucket" {
  value = aws_s3_bucket.state.bucket
}
