# Organization guardrails: OUs and a region allow-list SCP. Applied with the management account.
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
  access_key                  = local.access_key.management
  secret_key                  = local.secret_key
  skip_credentials_validation = local.floci
  skip_metadata_api_check     = local.floci
  skip_requesting_account_id  = local.floci
  dynamic "assume_role" {
    for_each = local.floci ? [] : [local.role_arn.management]
    content {
      role_arn = assume_role.value
    }
  }
  default_tags {
    tags = merge(local.base_tags, { stack = "management" })
  }
}

variable "allowed_regions" {
  description = "Regions workloads may use: primary + DR."
  type        = list(string)
  default     = ["us-east-1", "us-west-2"]
}

resource "aws_organizations_organization" "this" {
  feature_set                   = "ALL"
  enabled_policy_types          = ["SERVICE_CONTROL_POLICY", "TAG_POLICY"]
  aws_service_access_principals = ["sso.amazonaws.com", "cloudtrail.amazonaws.com", "guardduty.amazonaws.com"]
}

resource "aws_organizations_organizational_unit" "this" {
  for_each  = toset(["shared", "workloads", "sandbox"])
  name      = each.value
  parent_id = aws_organizations_organization.this.roots[0].id
}

data "aws_iam_policy_document" "region_allow_list" {
  statement {
    sid       = "DenyOutsideAllowedRegions"
    effect    = "Deny"
    resources = ["*"]
    # Global services are exempt; everything else must stay in the allowed regions.
    not_actions = [
      "iam:*", "organizations:*", "sts:*", "support:*", "route53:*", "cloudfront:*",
      "waf:*", "wafv2:*", "budgets:*", "ce:*", "sso:*", "identitystore:*", "health:*", "account:*",
    ]
    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }
}

data "aws_iam_policy_document" "protect_baseline" {
  statement {
    sid       = "ProtectAuditTrail"
    effect    = "Deny"
    resources = ["*"]
    actions = [
      "cloudtrail:StopLogging", "cloudtrail:DeleteTrail", "cloudtrail:UpdateTrail",
      "guardduty:DeleteDetector", "guardduty:DisassociateFromMasterAccount",
      "config:StopConfigurationRecorder", "config:DeleteConfigurationRecorder",
    ]
  }

  statement {
    sid       = "NoLeavingTheOrg"
    effect    = "Deny"
    resources = ["*"]
    actions   = ["organizations:LeaveOrganization"]
  }
}

resource "aws_organizations_policy" "region_allow_list" {
  name        = "region-allow-list"
  description = "Deny API calls outside the approved regions"
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.region_allow_list.json

  # The SCP policy type must be enabled on the root before any SCP can be created.
  depends_on = [aws_organizations_organization.this]
}

resource "aws_organizations_policy" "protect_baseline" {
  name        = "protect-baseline"
  description = "Keep audit and detection services on, and accounts in the org"
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.protect_baseline.json

  # The SCP policy type must be enabled on the root before any SCP can be created.
  depends_on = [aws_organizations_organization.this]
}

resource "aws_organizations_policy_attachment" "region_allow_list" {
  for_each  = toset(["shared", "workloads"])
  policy_id = aws_organizations_policy.region_allow_list.id
  target_id = aws_organizations_organizational_unit.this[each.value].id
}

resource "aws_organizations_policy_attachment" "protect_baseline" {
  for_each  = aws_organizations_organizational_unit.this
  policy_id = aws_organizations_policy.protect_baseline.id
  target_id = each.value.id
}

output "organization_id" {
  value = aws_organizations_organization.this.id
}

output "ou_ids" {
  value = { for k, ou in aws_organizations_organizational_unit.this : k => ou.id }
}
