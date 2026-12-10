# Shared services account: central image registry and CI publisher identity.
terraform {
  required_version = ">= 1.10"
  backend "s3" {}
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
    tags = merge(local.base_tags, { stack = "shared" })
  }
}

variable "services" {
  description = "Services that publish images."
  type        = list(string)
  default     = ["acme-api", "acme-worker"]
}

variable "github_owner" {
  description = "GitHub owner whose repos may assume CI roles."
  type        = string
  default     = "yashpatilofficial"
}

data "aws_organizations_organization" "this" {
  count = local.floci ? 0 : 1
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "kms" {
  # Standard key policy: the account root delegates to IAM; "*" here means this key only.
  #checkov:skip=CKV_AWS_111:key policy resource "*" is the key itself
  #checkov:skip=CKV_AWS_356:key policy resource "*" is the key itself
  #checkov:skip=CKV_AWS_109:key policy resource "*" is the key itself
  statement {
    sid       = "AccountAdmin"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}

resource "aws_kms_key" "artifacts" {
  description             = "acme shared artifacts"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms.json
}

resource "aws_kms_alias" "artifacts" {
  name          = "alias/acme-shared-artifacts"
  target_key_id = aws_kms_key.artifacts.key_id
}

# The image publisher role is only meaningful on real AWS (GitHub OIDC cannot reach Floci).
module "image_publisher" {
  count           = local.floci ? 0 : 1
  source          = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/github-oidc-role?ref=github-oidc-role-v1.0.0"
  name            = "acme-image-publisher"
  create_provider = true
  subjects        = ["repo:${var.github_owner}/acme-app:ref:refs/heads/main"]
  tags            = { ecr-pull = "allowed" }
}

module "ecr" {
  source          = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/ecr?ref=ecr-v1.0.0"
  repositories    = [for s in var.services : "acme/${s}"]
  organization_id = local.floci ? null : data.aws_organizations_organization.this[0].id
  push_role_arns  = local.floci ? [] : [module.image_publisher[0].role_arn]
  kms_key_arn     = aws_kms_key.artifacts.arn
}

resource "aws_s3_bucket" "artifacts" {
  #checkov:skip=CKV_AWS_18:access logs would need a log bucket that itself needs logs; CloudTrail data events cover audit
  #checkov:skip=CKV_AWS_144:cross-region replication is part of the DR tier for prod, not this dev slice
  #checkov:skip=CKV2_AWS_62:no consumer for object events on this bucket
  bucket = local.floci ? "acme-artifacts" : "acme-artifacts-${var.account_ids.shared}"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.artifacts.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    id     = "expire-noncurrent"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "ecr_repository_urls" {
  value = module.ecr.repository_urls
}
