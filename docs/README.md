# GitOps layout

The shared Kustomize bases hold the common setup. Each cluster overlay contains
only its differences: the root and child Application names and paths, storage,
and the example image reference. The setup script installs Argo CD and applies one
root Application. The root watches `clusters/<cluster>/apps/`, which installs
Workflows, the registry, its UI, and CI. The example Application in
`optional-apps/` stays inactive until added to the cluster's `apps/` overlay.
BeadyEye has its own `beadyeye/` overlay, enabled on K3s. Its Argo CD
Application uses the Helm chart from the BeadyEye repository.
CI and the registry UI point directly at their shared bases. K3s has a registry
overlay for its storage class and size; Minikube uses the registry base.

```text
base/                     shared Applications and workload manifests
bootstrap/base/           shared root Application
bootstrap/<cluster>/      root Application overlay
bootstrap/namespaces.yaml shared namespaces
clusters/<cluster>/       overlays for apps, image versions and K3s storage
config/k3s/               node-side HTTP registry mirror
scripts/bootstrap.sh      shared setup steps
```

The source app lives in [gitops-example-app](https://github.com/electrified/gitops-example-app).
Its Dockerfile runs the Go tests. The build Workflow fetches a chosen commit,
builds and pushes the image using rootless BuildKit, and reports the digest.
Promotion is a Git edit to the selected cluster's image tag or digest. Automatic
pruning is disabled.

Minikube uses its default storage class and K3s uses `local-path`. Both use
`localhost:5000` on the node for the registry; K3s needs the checked-in
`registries.yaml` installed on its node, while Minikube is started with an
insecure-registry flag. No DNS or ingress is required for this single-node setup.

[Bootstrap](01-bootstrap.md) · [Minikube registry](02-registry.md) · [K3s registry](k3s-registry.md) · [Build and promote](03-build-pipeline.md) · [Beadyeye](beadyeye.md) · [Recovery](04-deployment-recovery.md) · [Minikube](minikube.md)
