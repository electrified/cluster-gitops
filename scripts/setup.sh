#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
context="${1:-minikube}"

minikube -p "$context" addons disable registry

kubectl --context "$context" apply -f bootstrap/minikube/namespaces.yaml
kubectl --context "$context" apply --server-side -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/install.yaml

kubectl --context "$context" wait --for=condition=Established \
  crd/applications.argoproj.io --timeout=5m
kubectl --context "$context" -n argocd rollout status deployment/argocd-server --timeout=10m
kubectl --context "$context" -n argocd rollout status deployment/argocd-repo-server --timeout=10m
kubectl --context "$context" -n argocd rollout status statefulset/argocd-application-controller --timeout=10m

kubectl --context "$context" apply -f bootstrap/minikube/root.yaml
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/minikube-root --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/minikube-registry --timeout=10m
kubectl --context "$context" -n registry rollout status deployment/registry --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/minikube-registry-ui --timeout=10m
kubectl --context "$context" -n registry-ui rollout status deployment/registry-ui --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/minikube-workflows --timeout=10m
kubectl --context "$context" -n argo rollout status deployment/argo-workflows-server --timeout=10m
kubectl --context "$context" -n argo rollout status deployment/argo-workflows-workflow-controller --timeout=10m
kubectl --context "$context" wait --for=create \
  crd/workflowtemplates.argoproj.io --timeout=10m
kubectl --context "$context" wait --for=condition=Established \
  crd/workflowtemplates.argoproj.io --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced application/minikube-ci --timeout=10m
kubectl --context "$context" -n argocd get applications
