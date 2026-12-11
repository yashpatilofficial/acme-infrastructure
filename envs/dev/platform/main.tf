# Tier 1, layer 1: shared runtime for the dev environment (network, cluster, data stores).
terraform {
  required_version = ">= 1.10"
  backend "s3" {}
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region                      = var.region
  access_key                  = local.access_key.dev
  secret_key                  = local.secret_key
  skip_credentials_validation = local.floci
  skip_metadata_api_check     = local.floci
  skip_requesting_account_id  = local.floci
  s3_use_path_style           = local.floci
  dynamic "assume_role" {
    for_each = local.floci ? [] : [local.role_arn.dev]
    content {
      role_arn = assume_role.value
    }
  }
  default_tags {
    tags = local.tags
  }
}

variable "cidr_block" {
  description = "VPC CIDR for dev."
  type        = string
  default     = "10.20.0.0/16"
}

variable "cluster_admin_arns" {
  description = "Principals with cluster-admin (e.g. the Identity Center platform-admin role)."
  type        = list(string)
  default     = []
}

locals {
  name = "acme-dev"
  tags = merge(local.base_tags, { env = "dev", stack = "platform" })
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

  statement {
    sid       = "CloudWatchAlarmsToSns"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey*"]
    resources = ["*"]
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }
  }
}

resource "aws_kms_key" "data" {
  description             = "acme-dev data encryption (EKS secrets, RDS, Secrets Manager)"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms.json
}

resource "aws_kms_alias" "data" {
  name          = "alias/${local.name}-data"
  target_key_id = aws_kms_key.data.key_id
}

module "vpc" {
  source             = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/vpc?ref=vpc-v1.0.0"
  name               = local.name
  cidr_block         = var.cidr_block
  azs                = ["${var.region}a", "${var.region}b"]
  cluster_name       = local.name
  enable_nat_gateway = !local.floci
  tags               = local.tags
}

module "eks" {
  source                 = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/eks?ref=eks-v1.0.0"
  name                   = local.name
  subnet_ids             = module.vpc.subnet_ids_by_tier["app"]
  kms_key_arn            = aws_kms_key.data.arn
  admin_principal_arns   = var.cluster_admin_arns
  endpoint_public_access = false
  tags                   = local.tags
}

module "postgres" {
  source = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/rds-postgres?ref=rds-postgres-v1.1.0"
  name   = local.name
  # Floci reports a container IP that changes after a Docker restart; pods reach it as "floci".
  secret_host         = local.floci ? "floci" : null
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.subnet_ids_by_tier["data"]
  allowed_cidr_blocks = [var.cidr_block]
  kms_key_arn         = aws_kms_key.data.arn
  tags                = local.tags
}

module "kafka" {
  source              = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/kafka?ref=kafka-v1.0.0"
  name                = local.name
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.subnet_ids_by_tier["data"]
  allowed_cidr_blocks = [var.cidr_block]
  tags                = local.tags
}

# Loki chunk and index storage. Retention is enforced by Loki's compactor; the lifecycle rule is a backstop.
resource "aws_s3_bucket" "logs" {
  #checkov:skip=CKV_AWS_18:this is the log store itself; access logging it would recurse
  #checkov:skip=CKV_AWS_144:logs are rebuildable telemetry, not replicated
  #checkov:skip=CKV2_AWS_62:no consumer for object events on this bucket
  #checkov:skip=CKV_AWS_21:Loki writes immutable chunks; versioning only adds cost
  bucket = local.floci ? "${local.name}-logs" : "${local.name}-logs-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.data.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id
  rule {
    id     = "expire"
    status = "Enabled"
    filter {}
    expiration {
      days = 30
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket                  = aws_s3_bucket.logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "postgres_address" {
  value = module.postgres.address
}

output "kafka_bootstrap_brokers" {
  value = module.kafka.bootstrap_brokers
}

output "logs_bucket" {
  value = aws_s3_bucket.logs.bucket
}
