# GitOps layout

Each cluster has the same layout. The setup script installs Argo CD and applies
one root Application. The root watches `clusters/<cluster>/apps/`, which contains
the Applications for Workflows, the registry, its UI, and CI. The example
Application in `optional-apps/` stays inactive until an image has been built.

```text
bootstrap/<cluster>/       namespaces and root Application
clusters/<cluster>/apps/   enabled child Applications
clusters/<cluster>/ci/     WorkflowTemplate, builder RBAC and BuildKit settings
clusters/<cluster>/example/     reading-list Deployment, Service and PVC
clusters/<cluster>/registry/    Distribution registry and PVC
clusters/<cluster>/registry-ui/ registry browser
config/k3s/                node-side HTTP registry mirror
```

The source app lives in [gitops-example-app](https://github.com/electrified/gitops-example-app).
Its Dockerfile runs the Go tests. The build Workflow fetches a chosen commit,
builds and pushes the image using rootless BuildKit, and reports the digest.
Promotion is a Git edit to the selected cluster's Deployment image. Automatic
pruning is disabled.

Minikube uses its default storage class and K3s uses `local-path`. Both use
`localhost:5000` on the node for the registry; K3s needs the checked-in
`registries.yaml` installed on its node, while Minikube is started with an
insecure-registry flag. No DNS or ingress is required for this single-node setup.

[Bootstrap](01-bootstrap.md) · [Minikube registry](02-registry.md) · [K3s registry](k3s-registry.md) · [Build and promote](03-build-pipeline.md) · [Recovery](04-deployment-recovery.md) · [Minikube](minikube.md)
