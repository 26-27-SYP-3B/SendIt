#!/usr/bin/env bash
set -euo pipefail

image_ref=${1:?Specify the backend image with its SHA-256 digest.}
namespace=student-if240204
digest=${image_ref##*@}
if [[ ! "$image_ref" =~ ^ghcr\.io/(26-27-syp-3b|theodorrekrut)/sendit-backend:[a-zA-Z0-9._-]+@sha256:[0-9a-f]{64}$ ]]; then
  echo 'Expected a SendIt GHCR image with a tag and SHA-256 digest.' >&2
  exit 1
fi

test "$(kubectl config current-context)" = leocloud
test "$(kubectl config view --minify -o jsonpath='{..namespace}')" = "$namespace"
test "$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')" = 'https://api-server.cloud.htl-leonding.ac.at:6443'

kubectl -n "$namespace" get pvc sendit-data -o json | jq -e '.status.phase == "Bound"' >/dev/null
if [[ "$image_ref" == ghcr.io/26-27-syp-3b/sendit-backend:* ]]; then
  patch=$(jq -nc --arg image "$image_ref" '{spec: {template: {spec: {
    imagePullSecrets: [{name: "sendit-ghcr-pull"}],
    containers: [{name: "backend", image: $image}]
  }}}}')
  kubectl -n "$namespace" patch deployment sendit-backend --type=strategic --patch "$patch"
else
  kubectl -n "$namespace" set image deployment/sendit-backend "backend=$image_ref"
fi
kubectl -n "$namespace" rollout status deployment/sendit-backend --timeout=300s

test "$(kubectl -n "$namespace" get deployment sendit-backend -o jsonpath='{.spec.template.spec.containers[?(@.name=="backend")].image}')" = "$image_ref"
kubectl -n "$namespace" get pods -l app=sendit-backend -o json | jq -e --arg digest "$digest" '
  [.items[] | select(.metadata.deletionTimestamp == null)] |
  length > 0 and all(.[]; .status.phase == "Running" and
    any(.status.containerStatuses[]; .name == "backend" and .ready and (.imageID | endswith("@" + $digest))))
' >/dev/null
kubectl -n "$namespace" get pvc sendit-data -o json | jq -e '.status.phase == "Bound"' >/dev/null

for attempt in {1..12}; do
  status=$(curl --silent --show-error --max-time 10 --output /dev/null --write-out '%{http_code}' \
    https://if240204.cloud.htl-leonding.ac.at/overview) || status=000
  if [[ "$status" == 401 ]]; then
    echo "LeoCloud is healthy: $image_ref (HTTP 401 without a session)."
    exit 0
  fi
  sleep 5
done

echo "LeoCloud health check failed (HTTP $status)." >&2
exit 1
