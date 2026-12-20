# GitOps layout

Argo CD watches `clusters/minikube/apps/`. Applications in `optional-apps/` are inactive until moved there and pushed. Automatic pruning is disabled.

```text
bootstrap/minikube/       namespaces and root Argo CD Application
clusters/minikube/apps/   enabled child Applications; Workflows is enabled
clusters/minikube/ci/     WorkflowTemplate, builder RBAC and BuildKit settings
clusters/minikube/registry/  private registry resources
clusters/minikube/example/   reading-list Deployment, Service and PVC
```

The source app lives in [gitops-example-app](https://github.com/electrified/gitops-example-app). Its Dockerfile runs the Go tests. The build Workflow fetches a chosen commit, builds and pushes the image using rootless BuildKit, and reports the digest. Promotion is a Git edit to the Deployment's image field.

[Bootstrap](01-bootstrap.md) · [Registry](02-registry.md) · [Build and promote](03-build-pipeline.md) · [Recovery](04-deployment-recovery.md) · [Minikube](minikube.md)
