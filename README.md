# Cluster GitOps

Argo CD and Argo Workflows build and deploy a [reading-list app](https://github.com/electrified/gitops-example-app).
The checked-in configuration targets Minikube. The build reads an app commit from
GitHub, runs its tests in the Docker build, pushes an image to Minikube's registry,
and reports its digest. Argo CD deploys the digest recorded here.

## Setup

```sh
minikube start --cpus=4 --memory=6144 --insecure-registry=localhost:5000
scripts/setup.sh
kubectl --context minikube -n argocd get applications
```

The script installs a Distribution registry with persistent storage, installs
Argo CD, and creates the CI Application. Argo CD installs Workflows and the
registry UI. It is safe to run again. Push this repository and the app repository
so Argo CD and Workflows can read them. If this repository is private, configure
[Argo CD repository credentials](docs/01-bootstrap.md).

If Argo CD or Workflows stalls, inspect its pod and events:

```sh
kubectl --context minikube -n argocd get pods
kubectl --context minikube -n argo get pods
kubectl --context minikube -n argocd get events --sort-by=.lastTimestamp
```

## Build and deploy

Once `minikube-ci` is Synced, submit a build of a pushed app commit:

```sh
argo submit -n argo --from workflowtemplate/read-later-build \
  -p revision=FULL_APP_COMMIT --watch
```

You can also submit it from the Argo Workflows UI. Forward the server in one
terminal:

```sh
kubectl --context minikube -n argo port-forward svc/argo-workflows-server 2746:2746
```

Open <https://localhost:2746> and accept the local certificate warning. The
server uses client authentication. In another terminal, create a short-lived
login token:

```sh
kubectl --context minikube -n argo create token argo-workflows-server --duration=1h
```

Paste `Bearer ` followed by the token into the UI login. Keep the token private.
Choose namespace `argo`, open **Workflow Templates → read-later-build**, and
select **Submit**. Set `revision` to the full pushed app commit SHA (run
`git rev-parse HEAD` in the app checkout to get it). The Workflow page shows its
logs, version, and image digest. Leave `version` blank for a generated timestamp
tag, or enter a version such as `1.2.3`. The build also updates the `latest` tag,
while deployment uses the reported digest.

To browse built images in the registry UI, run:

```sh
kubectl --context minikube -n registry-ui port-forward svc/registry-ui 8081:80
```

Open <http://localhost:8081>. See [Minikube registry](docs/02-registry.md) for
details.

For a single-node K3s cluster, see [K3s registry](docs/k3s-registry.md).

Set `image` in [the Deployment](clusters/minikube/example/deployment.yaml) to the
Workflow's `localhost:5000/read-later@sha256:...` output. Move
`clusters/minikube/optional-apps/example.yaml` to `clusters/minikube/apps/example.yaml`,
commit and push, using GitHub's web editor if you prefer. Argo CD will deploy the
app. See [build and promotion](docs/03-build-pipeline.md) and
[Minikube registry](docs/02-registry.md) for details.
