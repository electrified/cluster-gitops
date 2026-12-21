# Minikube

Start a local cluster with enough memory for Argo CD, Argo Workflows and a build:

```sh
minikube start --cpus=4 --memory=6144 --insecure-registry=localhost:5000
scripts/setup.sh
kubectl --context minikube -n argocd get applications
```

The setup script installs Argo CD. Its root Application installs the Distribution
registry, registry UI, Argo Workflows and CI. Build an image, then enable the
reading-list Application as shown in [build and promote](03-build-pipeline.md).

To inspect Argo CD after setup:

```sh
kubectl --context minikube -n argocd get pods
kubectl --context minikube -n argocd port-forward svc/argocd-server 8443:443
```

Open <https://localhost:8443>. If a rollout stalls, use
`kubectl --context minikube -n argocd describe pod POD_NAME` and
`kubectl --context minikube -n argocd get events --sort-by=.lastTimestamp`.
