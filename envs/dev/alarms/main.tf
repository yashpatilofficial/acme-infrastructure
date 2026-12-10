# Tier 1, layer 3: CloudWatch alarms for the managed data stores, routed to one SNS topic.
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
  access_key                  = local.access_key.dev
  secret_key                  = local.secret_key
  skip_credentials_validation = local.floci
  skip_metadata_api_check     = local.floci
  skip_requesting_account_id  = local.floci
  dynamic "assume_role" {
    for_each = local.floci ? [] : [local.role_arn.dev]
    content {
      role_arn = assume_role.value
    }
  }
  default_tags {
    tags = merge(local.base_tags, { env = "dev", stack = "alarms" })
  }
}

variable "alert_email" {
  description = "Optional e-mail subscription for alerts (confirmation required)."
  type        = string
  default     = ""
}

data "aws_db_instances" "platform" {
  tags = { project = "acme", env = "dev", stack = "platform" }
}

data "aws_kms_alias" "data" {
  name = "alias/acme-dev-data"
}

locals {
  db_id = one(data.aws_db_instances.platform.instance_identifiers)

  rds_alarms = {
    cpu-high = {
      metric    = "CPUUtilization"
      operator  = "GreaterThanThreshold"
      threshold = 80
      desc      = "Postgres CPU above 80% for 15 minutes"
    }
    storage-low = {
      metric    = "FreeStorageSpace"
      operator  = "LessThanThreshold"
      threshold = 2 * 1024 * 1024 * 1024
      desc      = "Postgres free storage below 2 GiB"
    }
    connections-high = {
      metric    = "DatabaseConnections"
      operator  = "GreaterThanThreshold"
      threshold = 60
      desc      = "Postgres connections above 60 (pool exhaustion risk on a micro instance)"
    }
  }
}

resource "aws_sns_topic" "alerts" {
  name              = "acme-dev-alerts"
  kms_master_key_id = data.aws_kms_alias.data.target_key_arn
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "rds" {
  for_each            = local.rds_alarms
  alarm_name          = "acme-dev-postgres-${each.key}"
  alarm_description   = each.value.desc
  namespace           = "AWS/RDS"
  metric_name         = each.value.metric
  dimensions          = { DBInstanceIdentifier = local.db_id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  comparison_operator = each.value.operator
  threshold           = each.value.threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

output "alerts_topic_arn" {
  value = aws_sns_topic.alerts.arn
}
