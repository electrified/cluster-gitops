#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
context="${1:-k3s-server}"

kubectl --context "$context" apply -f clusters/k3s/registry/namespace.yaml
kubectl --context "$context" apply -f clusters/k3s/registry/
kubectl --context "$context" -n registry rollout status deployment/registry --timeout=10m
kubectl --context "$context" -n registry rollout status deployment/registry-ui --timeout=10m
