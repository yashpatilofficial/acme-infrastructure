#!/usr/bin/env bash
# Local stand-in for the EKS data plane: a k3d (k3s) cluster on the same Docker network as Floci,
# so pods reach emulated RDS/MSK/Secrets Manager by container name. Terraform still owns the EKS
# control-plane resource (Floci runs it in mock mode); see docs/adr/0009-floci-and-k3d.md.
#
# The node's IP on the shared network can change when Docker restarts, and k3s's built-in
# network policy controller then exits on every start ("failed to find interface with specified
# node ip"). It is disabled so the cluster survives restarts; Istio does the workload access control.
set -euo pipefail
name=${1:-acme-dev}

if k3d cluster list -o json | jq -e --arg n "$name" '.[] | select(.name == $n)' >/dev/null; then
  echo "cluster $name already exists"
else
  k3d cluster create "$name" \
    --network acme \
    --servers 1 --agents 0 \
    --image rancher/k3s:v1.34.1-k3s1 \
    --port "8080:80@loadbalancer" \
    --port "8443:443@loadbalancer" \
    --k3s-arg "--disable=traefik@server:0" \
    --k3s-arg "--disable-network-policy@server:0" \
    --wait --timeout 180s
fi

kubectl config use-context "k3d-$name" >/dev/null
kubectl wait --for=condition=Ready node --all --timeout=120s
echo "kubectl context: k3d-$name"
