# ADR-0004: One codebase for Floci and AWS via a target variable

- Status: accepted
- Date: 2026-12-11

## Context

A local-only variant of the Terraform would drift from the real design.

## Decision

- `var.target = floci | aws`. Differences are confined to provider configuration
  (endpoint from `AWS_ENDPOINT_URL`, `assume_role` only on AWS) and a few explicit conditionals
  (`local.floci`) such as bucket name suffixes and OIDC roles that need a real issuer.
- On Floci the access key is the account ID, which simulates management, shared and dev accounts.

## Consequences

Every `local.floci` branch is a place where the local run proves less; they are kept few and named.
