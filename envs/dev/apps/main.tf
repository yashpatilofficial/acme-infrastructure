# Tier 1, layer 2: per-service resources. Finds the platform layer by tags, never by reading its state.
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
    postgresql = {
      source  = "cyrilgdn/postgresql"
      version = "~> 1.27"
    }
    kafka = {
      source  = "Mongey/kafka"
      version = "~> 0.13"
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

variable "floci_hosts" {
  description = "How Floci-emulated endpoints are reached: from this machine (Terraform providers) and from pods (k3d on the shared Docker network)."
  type = object({
    postgres_from_host = string
    kafka_from_host    = string
    postgres_from_pods = string
  })
  default = {
    postgres_from_host = "localhost"
    kafka_from_host    = "localhost:9300"
    postgres_from_pods = "floci"
  }
}

locals {
  env       = "dev"
  namespace = "acme"
  tags      = merge(local.base_tags, { env = local.env, stack = "apps" })
  discover  = { project = "acme", env = local.env, stack = "platform" }
}

# ---------- discovery by tag ----------
data "aws_db_instances" "platform" {
  tags = local.discover
}

data "aws_db_instance" "postgres" {
  db_instance_identifier = one(data.aws_db_instances.platform.instance_identifiers)
}

data "aws_resourcegroupstaggingapi_resources" "kafka" {
  resource_type_filters = ["kafka:cluster"]
  dynamic "tag_filter" {
    for_each = local.discover
    content {
      key    = tag_filter.key
      values = [tag_filter.value]
    }
  }
}

data "aws_msk_bootstrap_brokers" "kafka" {
  cluster_arn = one(data.aws_resourcegroupstaggingapi_resources.kafka.resource_tag_mapping_list).resource_arn
}

data "aws_kms_alias" "data" {
  name = "alias/acme-${local.env}-data"
}

data "aws_secretsmanager_secret_version" "postgres_master" {
  secret_id = "acme-${local.env}/master"
}

locals {
  kafka_arn     = one(data.aws_resourcegroupstaggingapi_resources.kafka.resource_tag_mapping_list).resource_arn
  kafka_brokers = coalesce(data.aws_msk_bootstrap_brokers.kafka.bootstrap_brokers_sasl_iam, data.aws_msk_bootstrap_brokers.kafka.bootstrap_brokers)
  pg_master     = jsondecode(data.aws_secretsmanager_secret_version.postgres_master.secret_string)
  pg_host_pods  = local.floci ? var.floci_hosts.postgres_from_pods : data.aws_db_instance.postgres.address
}

provider "postgresql" {
  host      = local.floci ? var.floci_hosts.postgres_from_host : data.aws_db_instance.postgres.address
  port      = data.aws_db_instance.postgres.port
  username  = local.pg_master.username
  password  = local.pg_master.password
  sslmode   = "require"
  superuser = false
}

provider "kafka" {
  bootstrap_servers = local.floci ? [var.floci_hosts.kafka_from_host] : split(",", local.kafka_brokers)
  tls_enabled       = !local.floci
  sasl_mechanism    = local.floci ? null : "aws-iam"
}

# ---------- services ----------
module "acme_api" {
  source    = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/app-service?ref=app-service-v1.0.0"
  name      = "acme-api"
  env       = local.env
  namespace = local.namespace
  database = {
    host = local.pg_host_pods
    port = data.aws_db_instance.postgres.port
  }
  kafka = {
    bootstrap_brokers = local.kafka_brokers
    cluster_arn       = local.kafka_arn
    owned_topics      = { "item.created" = { partitions = 3 } }
  }
  replication_factor = local.floci ? 1 : 3
  kms_key_arn        = data.aws_kms_alias.data.target_key_arn
  eks_cluster_name   = local.floci ? null : "acme-${local.env}"
  extra_env          = { LOG_LEVEL = "info" }
  tags               = local.tags
}

module "acme_worker" {
  source    = "git::https://github.com/yashpatilofficial/acme-terraform-modules.git//modules/app-service?ref=app-service-v1.0.0"
  name      = "acme-worker"
  env       = local.env
  namespace = local.namespace
  database = {
    host = local.pg_host_pods
    port = data.aws_db_instance.postgres.port
  }
  kafka = {
    bootstrap_brokers = local.kafka_brokers
    cluster_arn       = local.kafka_arn
    owned_topics      = { "item.dlq" = { partitions = 1, retention_ms = 1209600000 } }
    consumed_topics   = ["item.created"]
    consumer_group    = "acme-worker"
  }
  replication_factor = local.floci ? 1 : 3
  kms_key_arn        = data.aws_kms_alias.data.target_key_arn
  eks_cluster_name   = local.floci ? null : "acme-${local.env}"
  extra_env          = { LOG_LEVEL = "info" }
  tags               = local.tags

  depends_on = [module.acme_api] # item.created must exist before the consumer's grants
}

output "service_secrets" {
  value = {
    acme-api    = module.acme_api.secret_name
    acme-worker = module.acme_worker.secret_name
  }
}

output "service_roles" {
  value = {
    acme-api    = module.acme_api.role_arn
    acme-worker = module.acme_worker.role_arn
  }
}
