#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
cluster="$1"
context="$2"
app_prefix=""
if [[ "$cluster" == minikube ]]; then
  app_prefix="minikube-"
fi

kubectl --context "$context" apply -f bootstrap/namespaces.yaml
shopt -s nullglob globstar
for secret in clusters/"$cluster"/secrets/**/*.enc.yaml; do
  sops --decrypt "$secret" | kubectl --context "$context" apply -f -
done
kubectl --context "$context" apply --server-side -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/install.yaml

kubectl --context "$context" wait --for=condition=Established \
  crd/applications.argoproj.io --timeout=5m
kubectl --context "$context" -n argocd rollout status deployment/argocd-server --timeout=10m
kubectl --context "$context" -n argocd rollout status deployment/argocd-repo-server --timeout=10m
kubectl --context "$context" -n argocd rollout status statefulset/argocd-application-controller --timeout=10m

kubectl --context "$context" apply -k "bootstrap/$cluster"
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced "application/${app_prefix}root" --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced "application/${app_prefix}registry" --timeout=10m
kubectl --context "$context" -n registry rollout status deployment/registry --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced "application/${app_prefix}registry-ui" --timeout=10m
kubectl --context "$context" -n registry-ui rollout status deployment/registry-ui --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced "application/${app_prefix}workflows" --timeout=10m
kubectl --context "$context" -n argo rollout status deployment/argo-workflows-server --timeout=10m
kubectl --context "$context" -n argo rollout status deployment/argo-workflows-workflow-controller --timeout=10m
kubectl --context "$context" wait --for=create \
  crd/workflowtemplates.argoproj.io --timeout=10m
kubectl --context "$context" wait --for=condition=Established \
  crd/workflowtemplates.argoproj.io --timeout=10m
kubectl --context "$context" -n argocd wait \
  --for=jsonpath='{.status.sync.status}'=Synced "application/${app_prefix}ci" --timeout=10m
kubectl --context "$context" -n argo rollout status deployment/ci-artifacts --timeout=5m
kubectl --context "$context" -n argocd get applications
