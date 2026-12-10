# Real AWS: state in the shared account, reached by assuming the state role.
bucket       = "acme-tfstate-REPLACE_WITH_SHARED_ACCOUNT_ID"
region       = "us-east-1"
use_lockfile = true
encrypt      = true
assume_role = {
  role_arn = "arn:aws:iam::REPLACE_WITH_SHARED_ACCOUNT_ID:role/acme-terraform-state"
}
