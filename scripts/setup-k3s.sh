#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
context="${1:-k3s-server}"

kubectl --context "$context" apply -f bootstrap/k3s/namespaces.yaml
kubectl --context "$context" apply --server-side -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/install.yaml

kubectl --context "$context" wait --for=condition=Established \
  crd/applications.argoproj.io --timeout=5m
kubectl --context "$context" -n argocd rollout status deployment/argocd-server --timeout=10m
kubectl --context "$context" -n argocd rollout status deployment/argocd-repo-server --timeout=10m
kubectl --context "$context" -n argocd rollout status statefulset/argocd-application-controller --timeout=10m

kubectl --context "$context" apply -f bootstrap/k3s/root.yaml
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/k3s-root --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/k3s-registry --timeout=10m
kubectl --context "$context" -n registry rollout status deployment/registry --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/k3s-registry-ui --timeout=10m
kubectl --context "$context" -n registry-ui rollout status deployment/registry-ui --timeout=10m
kubectl --context "$context" -n registry delete deployment/registry-ui service/registry-ui --ignore-not-found
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/k3s-workflows --timeout=10m
kubectl --context "$context" -n argo rollout status deployment/argo-workflows-server --timeout=10m
kubectl --context "$context" -n argo rollout status deployment/argo-workflows-workflow-controller --timeout=10m
kubectl --context "$context" wait --for=create \
  crd/workflowtemplates.argoproj.io --timeout=10m
kubectl --context "$context" wait --for=condition=Established \
  crd/workflowtemplates.argoproj.io --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/k3s-ci --timeout=10m
kubectl --context "$context" -n argocd get applications
