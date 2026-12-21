#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
context="${1:-minikube}"

minikube -p "$context" addons disable registry

kubectl --context "$context" apply -f clusters/minikube/registry/namespace.yaml
kubectl --context "$context" apply -f clusters/minikube/registry/
kubectl --context "$context" -n registry rollout status deployment/registry --timeout=10m

kubectl --context "$context" apply -f bootstrap/minikube/namespaces.yaml
kubectl --context "$context" apply --server-side -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/install.yaml

kubectl --context "$context" wait --for=condition=Established \
  crd/applications.argoproj.io --timeout=5m
kubectl --context "$context" -n argocd rollout status deployment/argocd-server --timeout=5m
kubectl --context "$context" -n argocd rollout status deployment/argocd-repo-server --timeout=5m
kubectl --context "$context" -n argocd rollout status statefulset/argocd-application-controller --timeout=5m

kubectl --context "$context" apply -f bootstrap/minikube/root.yaml
kubectl --context "$context" wait --for=condition=Established \
  crd/workflowtemplates.argoproj.io --timeout=5m
kubectl --context "$context" apply -f bootstrap/minikube/ci.yaml
kubectl --context "$context" -n argocd get applications
