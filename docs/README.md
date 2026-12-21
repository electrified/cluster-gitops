# GitOps layout

Argo CD watches `clusters/minikube/apps/`. The setup script also applies the CI Application after Workflows is ready. The example Application in `optional-apps/` stays inactive until an image has been built. Automatic pruning is disabled.

```text
bootstrap/minikube/       namespaces, root and CI Argo CD Applications
clusters/minikube/apps/   enabled child Applications; Workflows is enabled
clusters/minikube/ci/     WorkflowTemplate, builder RBAC and BuildKit settings
clusters/minikube/example/   reading-list Deployment, Service and PVC
clusters/minikube/registry/  Distribution registry and PVC
```

The source app lives in [gitops-example-app](https://github.com/electrified/gitops-example-app). Its Dockerfile runs the Go tests. The build Workflow fetches a chosen commit, builds and pushes the image to the Distribution registry using rootless BuildKit, and reports the digest. Promotion is a Git edit to the Deployment's image field.

[Bootstrap](01-bootstrap.md) · [Minikube registry](02-registry.md) · [K3s registry](k3s-registry.md) · [Build and promote](03-build-pipeline.md) · [Recovery](04-deployment-recovery.md) · [Minikube](minikube.md)
