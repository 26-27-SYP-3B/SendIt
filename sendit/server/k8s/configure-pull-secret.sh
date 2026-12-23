#!/usr/bin/env bash
set -euo pipefail

username=${1:?Enter your GitHub username as the argument.}
namespace=student-if240204

test "$(kubectl config current-context)" = leocloud
test "$(kubectl config view --minify -o jsonpath='{..namespace}')" = "$namespace"
test "$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')" = 'https://api-server.cloud.htl-leonding.ac.at:6443'

read -r -s -p 'GHCR token with read:packages: ' pull_token
printf '\n'
test -n "$pull_token"

printf '%s' "$pull_token" | jq -Rs --arg username "$username" '
  {auths: {"ghcr.io": {
    auth: (($username + ":" + .) | @base64)
  }}} | tojson | @base64 |
  {apiVersion: "v1", kind: "Secret", type: "kubernetes.io/dockerconfigjson",
    metadata: {name: "sendit-ghcr-pull"}, data: {".dockerconfigjson": .}}
' | kubectl -n "$namespace" apply --server-side --field-manager=sendit-cd-setup -f -

unset pull_token
