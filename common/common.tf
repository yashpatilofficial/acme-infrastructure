# Shared by every stack through a symlink, so the target switch is defined once.
variable "target" {
  description = "Where to deploy: floci (local AWS emulator) or aws."
  type        = string
  default     = "floci"

  validation {
    condition     = contains(["floci", "aws"], var.target)
    error_message = "target must be floci or aws."
  }
}

variable "region" {
  description = "Primary region (the SCP allow-lists this plus the DR region)."
  type        = string
  default     = "us-east-1"
}

variable "account_ids" {
  description = "Account IDs by role. On Floci the access key is the account ID, so fixed placeholders simulate three accounts."
  type = object({
    management = string
    shared     = string
    dev        = string
  })
  default = {
    management = "111111111111"
    shared     = "222222222222"
    dev        = "333333333333"
  }
}

variable "terraform_role_name" {
  description = "Role assumed in each account when target = aws."
  type        = string
  default     = "acme-terraform"
}

locals {
  floci = var.target == "floci"

  # Floci: the access key selects the account. AWS: assume the deploy role in that account.
  access_key = { for k, id in var.account_ids : k => (local.floci ? id : null) }
  secret_key = local.floci ? "test" : null
  role_arn   = { for k, id in var.account_ids : k => "arn:aws:iam::${id}:role/${var.terraform_role_name}" }

  base_tags = {
    project    = "acme"
    managed-by = "terraform"
    repo       = "acme-infrastructure"
  }
}
