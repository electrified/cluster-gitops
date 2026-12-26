# Cluster GitOps

Argo CD and Argo Workflows build and deploy a [reading-list app](https://github.com/electrified/gitops-example-app)
or [beadyeye](https://github.com/electrified/beadyeye) on Minikube or a single-node K3s cluster. The build reads an app commit from
GitHub, runs its tests in a visible workflow step, pushes an image to the
cluster's registry, and reports its digest. Argo CD deploys the digest recorded
here. Test reports, logs and workspace archives are available in the
[workflow artifacts](docs/03-build-pipeline.md#inspect-test-results-and-workspace).

## Setup

```sh
minikube start --cpus=4 --memory=6144 --insecure-registry=localhost:5000
scripts/setup.sh
kubectl --context minikube -n argocd get applications
```

For K3s, configure its HTTP registry mirror on the node, then run:

```sh
scripts/setup-k3s.sh k3s-server
kubectl --context k3s-server -n argocd get applications
```

See [K3s setup](docs/k3s-registry.md) for the node configuration. Both scripts
install Argo CD; each root Application installs Workflows, Distribution registry,
the registry UI, and CI. App deployments stay inactive until their first images
have been built. Push this repository and the app repository before setup so
Argo CD and Workflows can read them. For a private configuration repository,
configure [Argo CD repository credentials](docs/01-bootstrap.md).

Use `k3s-server` wherever the commands below show `minikube` when working with
K3s.

If Argo CD or Workflows stalls, inspect its pod and events:

```sh
kubectl --context minikube -n argocd get pods
kubectl --context minikube -n argo get pods
kubectl --context minikube -n argocd get events --sort-by=.lastTimestamp
```

## Build and deploy

Once the cluster's CI Application is Synced, submit a build of a pushed app commit.
The `argo` CLI uses your current kubeconfig context:

```sh
argo submit -n argo --from workflowtemplate/read-later-build \
  -p revision=FULL_APP_COMMIT --watch
```

You can also submit it from the Argo Workflows UI. On Orinoco, use the
[Argo Workflows HTTPS endpoint and login instructions](docs/cluster-access.md#sign-in-to-argo-workflows).
On Minikube, forward the server in one terminal:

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

To browse built images in the registry UI, run with your cluster context:

```sh
kubectl --context minikube -n registry-ui port-forward svc/registry-ui 8081:80
```

Open <http://localhost:8081>. See [Minikube registry](docs/02-registry.md) for
details.

Set `digest` in the selected cluster's `example/kustomization.yaml` to the
Workflow's `sha256:...` output. Add `../optional-apps` to that cluster's
`apps/kustomization.yaml`, commit and push. Argo CD will deploy the app. See
[build and promotion](docs/03-build-pipeline.md) for details.

To build and deploy beadyeye, see [beadyeye deployment](docs/beadyeye.md). Build
and promote an image separately in each cluster because each has its own registry.

To run the same projects in Woodpecker alongside Argo Workflows, see the
[private Woodpecker CLI setup](docs/woodpecker.md#run-privately-from-the-cli).
