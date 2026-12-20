# Minikube

Start a local cluster with enough memory for Argo CD, Argo Workflows and a build:

```sh
minikube start --cpus=4 --memory=6144
kubectl --context minikube get nodes,storageclass
scripts/setup.sh
```

The root Argo CD Application installs Workflows. The registry, CI WorkflowTemplate and reading-list Deployment become active when their Application YAML is moved from `optional-apps/` to `apps/` and pushed to Git. Set up their dependencies in that order: registry, CI, build, Deployment. Follow [build and promote](03-build-pipeline.md).

To inspect Argo CD after setup:

```sh
kubectl --context minikube -n argocd get pods
kubectl --context minikube -n argocd get applications
kubectl --context minikube -n argocd port-forward svc/argocd-server 8443:443
```

Open <https://localhost:8443>. To inspect a stalled rollout, use `kubectl --context minikube -n argocd describe pod POD_NAME` and `kubectl --context minikube -n argocd get events --sort-by=.lastTimestamp`. A first image pull can take time; check the pod reason before changing the timeout.

The supplied registry PVC uses Minikube's `standard` StorageClass. A `NodePort` may not be directly reachable from the host with Docker drivers on macOS, Windows or WSL. The builder, node and workstation must all reach the same registry name over TLS; a temporary `minikube service --url` tunnel does not meet that requirement. See Minikube's [storage](https://minikube.sigs.k8s.io/docs/handbook/persistent_volumes/) and [service access](https://minikube.sigs.k8s.io/docs/handbook/accessing/) guides.
