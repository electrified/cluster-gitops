# Build and promote the reading-list app

The source and Dockerfile live in [gitops-example-app](https://github.com/electrified/gitops-example-app). Push that repository to GitHub before submitting a build. The WorkflowTemplate checks out the requested commit; BuildKit runs the tests in the Dockerfile, builds an image, pushes it to the registry, and reports its digest.

## Prerequisites

1. Install Argo Workflows through the enabled `clusters/minikube/apps/workflows.yaml` Application. Wait for `workflows.argoproj.io` and `workflowtemplates.argoproj.io` CRDs to become established.
2. Configure and enable the [private registry](02-registry.md). Its name `registry.home.arpa:30443` must resolve from nodes and build pods and match its TLS certificate. Edit this name in `clusters/minikube/ci/buildkit-config.yaml`, `clusters/minikube/ci/workflow.yaml` and the Deployment if yours differs.
3. Create a ConfigMap named `registry-ca` in `argo` containing `ca.crt`, the registry's public CA certificate. The builder uses it through BuildKit's registry configuration. Create a `registry-push` Secret in `argo` and a `registry-pull` Secret in `example`, both of type `kubernetes.io/dockerconfigjson` with key `.dockerconfigjson`. The registry's basic authentication gives both credentials push access. Restore these with SOPS or your own secret process, outside the Argo CD source directories.
4. Move `clusters/minikube/optional-apps/ci.yaml` into `clusters/minikube/apps/`, commit and push. Check that `minikube-ci` is synced and `kubectl --context minikube -n argo get workflowtemplate/read-later-build` succeeds.

The BuildKit pod requests 500m CPU and 1 GiB memory, and can use up to 2 CPUs and 4 GiB. Its rootless mode needs unconfined seccomp and AppArmor; a cluster policy that disallows those settings will reject the pod. The workflow service account can only write its own task results. The builder has registry credentials, so submit trusted app commits only.

## Build

From a checkout of the app repository:

```sh
revision=$(git rev-parse HEAD)
argo submit -n argo --from workflowtemplate/read-later-build \
  -p revision="$revision" --watch
```

Use the full commit SHA. The Workflow has a fixed public source URL and defaults to `registry.home.arpa:30443/read-later` as its image repository. For a different registry, edit its `image` parameter in Git or pass `-p image=REGISTRY/REPOSITORY`. The image is tagged with the commit SHA. BuildKit writes the pushed digest into the Workflow's `image` output parameter and logs the full `repository@sha256:digest` reference. Inspect it with `argo get -n argo WORKFLOW_NAME` or `kubectl --context minikube -n argo get workflow WORKFLOW_NAME -o yaml`.

## Promote

Edit `clusters/minikube/example/deployment.yaml` and set `image` to the Workflow's full digest reference. Then move `clusters/minikube/optional-apps/example.yaml` to `clusters/minikube/apps/example.yaml`, commit and push. Check the Argo CD Application and Deployment:

```sh
kubectl --context minikube -n argocd get applications
kubectl --context minikube -n example rollout status deployment/read-later --timeout=5m
kubectl --context minikube -n example port-forward svc/read-later 8080:80
```

Open <http://localhost:8080>. Later promotions change only the image reference in Git. To roll back, revert that Git change, provided the previous digest remains in the registry. The app's `/data` directory is backed by `read-later-data`; keep one replica with the `Recreate` strategy and back up the PVC if its data matters.

For a private app repository, add a Git credential to the Workflow's `git` artifact as described in the [Argo Git artifact example](https://github.com/argoproj/argo-workflows/blob/main/examples/input-artifact-git.yaml). The current Workflow assumes public read access.
