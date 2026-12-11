#!/usr/bin/env bash
# Bring the local environment back after Docker restarts, keeping all data.
#
# Floci (persistent mode) reloads its state and recreates RDS containers on its own, but on
# shutdown it also tries to stop and remove the Redpanda (MSK) container and never recreates
# it. Its data volume is always kept, so this script saves each MSK container's definition
# while it exists and recreates the container on that same volume if Floci removed it.
set -euo pipefail
cd "$(dirname "$0")/.."
cluster=${1:-acme-dev}
specs=.floci
mkdir -p "$specs"

make --no-print-directory floci-up

for c in $(docker ps -a --filter label=io.floci.service=msk --format '{{.Names}}'); do
  docker container inspect "$c" > "$specs/$c.json"
done

recreate() {
  local spec=$1 args=() line
  while IFS= read -r line; do args+=("$line"); done < <(jq -r '.[0] |
    (.Config.Labels | to_entries[] | "--label", "\(.key)=\(.value)"),
    (.Config.Env[] | "-e", .),
    (.HostConfig.PortBindings | to_entries[] | "-p", "\(.value[0].HostPort):\(.key)"),
    (.Mounts[] | select(.Type == "volume") | "-v", "\(.Name):\(.Destination)"),
    "--entrypoint", .Config.Entrypoint[0], .Image, .Config.Cmd[]' "$spec")
  docker run -d --name "$(jq -r '.[0].Name | ltrimstr("/")' "$spec")" --network acme "${args[@]}" >/dev/null
}

# Floci loads its MSK records lazily, so right after start-up its API may not list them yet;
# the saved definitions and their data volumes are the reliable source instead.
for spec in "$specs"/*.json; do
  [ -f "$spec" ] || continue
  b=$(basename "$spec" .json)
  docker container inspect "$b" >/dev/null 2>&1 && continue # the volume has the same name
  vol=$(jq -r '.[0].Mounts[] | select(.Type == "volume") | .Name' "$spec" | head -1)
  if ! docker volume inspect "$vol" >/dev/null 2>&1; then rm "$spec"; continue; fi # torn down by make down
  echo "recreating MSK broker $b on its existing data volume"
  recreate "$spec"
done

# Start service containers that only stopped (ECR registry, MSK when Floci's removal failed).
stopped=$(docker ps -a --filter label=floci=true --filter status=exited --format '{{.Names}}')
if [ -n "$stopped" ]; then docker start $stopped >/dev/null; fi

if ! docker ps --format '{{.Names}}' | grep -qx "k3d-$cluster-server-0"; then
  k3d cluster start "$cluster"
fi
kubectl --context "k3d-$cluster" wait --for=condition=Ready node --all --timeout=180s >/dev/null
echo "Floci and cluster $cluster are up; Argo CD reconciles the rest (make -C ../acme-platform status)"
