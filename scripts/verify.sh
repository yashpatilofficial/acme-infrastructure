#!/usr/bin/env bash
# Post-apply checks: resources exist in the right simulated account, tag discovery worked,
# and every stack is idempotent (a second plan is empty).
set -euo pipefail
cd "$(dirname "$0")/.."
tfvars="$PWD/targets/floci.tfvars"
ok() { echo "ok   $*"; }
fail() { echo "FAIL $*"; exit 1; }
as() { AWS_ACCESS_KEY_ID=$1 "${@:2}"; } # on Floci the access key selects the account

as 111111111111 aws organizations describe-organization --query Organization.Id --output text | grep -q '^o-' \
  && ok "organization exists (management)" || fail "organization"
n=$(as 111111111111 aws organizations list-policies --filter SERVICE_CONTROL_POLICY \
  --query "length(Policies[?Name=='region-allow-list'])" --output text)
[ "$n" = 1 ] && ok "region allow-list SCP" || fail "SCP"

as 222222222222 aws ecr describe-repositories --query 'repositories[].repositoryName' --output text | grep -q 'acme/acme-api' \
  && ok "central ECR repositories (shared)" || fail "ECR"

as 333333333333 aws ec2 describe-subnets --filters Name=tag:project,Values=acme Name=tag:net-tier,Values=data \
  --query 'length(Subnets)' --output text | grep -qx 2 && ok "data-tier subnets tagged (dev)" || fail "subnets"
as 333333333333 aws rds describe-db-instances --db-instance-identifier acme-dev \
  --query 'DBInstances[0].DBInstanceStatus' --output text | grep -qx available && ok "postgres available" || fail "postgres"
as 333333333333 aws eks describe-cluster --name acme-dev --query cluster.status --output text | grep -qx ACTIVE \
  && ok "EKS control plane active" || fail "eks"
as 333333333333 aws s3api get-bucket-encryption --bucket acme-dev-logs \
  --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm' --output text \
  | grep -qx 'aws:kms' && ok "log bucket encrypted (dev)" || fail "log bucket"

for svc in acme-api acme-worker; do
  as 333333333333 aws secretsmanager get-secret-value --secret-id "acme/dev/$svc" --query SecretString --output text \
    | jq -e '.DATABASE_URL and .KAFKA_BROKERS' >/dev/null && ok "runtime secret acme/dev/$svc" || fail "secret $svc"
done

as 333333333333 aws cloudwatch describe-alarms --alarm-name-prefix acme-dev-postgres \
  --query 'length(MetricAlarms)' --output text | grep -qx 3 && ok "postgres alarms" || fail "alarms"

for s in accounts/management accounts/shared envs/dev/platform envs/dev/apps envs/dev/alarms; do
  make --no-print-directory init STACK="$s" >/dev/null
  if (cd "$s" && terraform plan -detailed-exitcode -input=false -var-file="$tfvars" >/dev/null); then
    ok "no drift: $s"
  else
    fail "drift or error: $s"
  fi
done
echo "all checks passed"
