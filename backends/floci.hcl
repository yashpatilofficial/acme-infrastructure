# State lives in the shared account's bucket inside Floci. Key is passed per stack by the Makefile.
bucket                      = "acme-tfstate"
region                      = "us-east-1"
use_lockfile                = true
use_path_style              = true
access_key                  = "222222222222"
secret_key                  = "test"
skip_credentials_validation = true
skip_region_validation      = true
skip_requesting_account_id  = true
skip_metadata_api_check     = true
endpoints = {
  s3  = "http://localhost:4566"
  sts = "http://localhost:4566"
}
