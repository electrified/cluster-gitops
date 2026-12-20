# Cluster GitOps

Argo CD, Argo Workflows, an optional image registry, and a [reading-list app](https://github.com/electrified/gitops-example-app). Workflows builds the app's Dockerfile from a chosen Git commit. Argo CD deploys the resulting image after its digest is committed here.

The checked-in configuration targets Minikube. The setup script accepts another kubeconfig context, but the manifests still use the `minikube` directory and its `standard` StorageClass. Edit those for a different cluster.

## Bootstrap

```sh
minikube start --cpus=4 --memory=6144
scripts/setup.sh
kubectl --context minikube -n argocd get applications
```

The script installs Argo CD `v3.6.7`. The root Application then installs Argo Workflows. It does not deploy the reading-list app until an image has been built. Push this repository and the [app repository](https://github.com/electrified/gitops-example-app) before expecting Argo CD or Workflows to read them. For a private GitOps repository, configure [Argo CD repository credentials](docs/01-bootstrap.md) first.

If setup stops while waiting for `argocd-server`, inspect the pod before rerunning:

```sh
kubectl --context minikube -n argocd get pods -o wide
kubectl --context minikube -n argocd describe deployment argocd-server
kubectl --context minikube -n argocd get events --sort-by=.lastTimestamp
```

A pending pod, failed image pull, crash, or failed readiness probe needs a different fix. The timeout alone does not identify which happened. See [bootstrap](docs/01-bootstrap.md).

## Build and deploy the app

The registry Application is in `clusters/minikube/optional-apps/`. Configure its storage, TLS, DNS and Secrets before moving it into `apps/`. Once the registry is healthy, create the builder's `registry-ca` and `registry-push` resources in `argo`, and `registry-pull` in `example`. See [build and promotion](docs/03-build-pipeline.md).

After Workflows CRDs are ready, move `optional-apps/ci.yaml` into `apps/` and push. Submit a build of a commit from the app repository:

```sh
argo submit -n argo --from workflowtemplate/read-later-build \
  -p revision=FULL_APP_COMMIT --watch
```

The Workflow output is `registry.home.arpa:30443/read-later@sha256:...`. Put it in [the Deployment](clusters/minikube/example/deployment.yaml), then move `optional-apps/example.yaml` into `apps/` and push. Argo CD will deploy it. The app uses a 1 GiB PVC for its JSON data; keep one replica and back up the volume if the data matters.

The `argo` CLI is only needed for build submission. [Minikube](docs/minikube.md) and [recovery](docs/04-deployment-recovery.md) have the remaining commands. Nothing in this repository has been deployed to the user's cluster from this workspace.
