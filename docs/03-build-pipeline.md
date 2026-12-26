# Build and promote the reading-list app

The source and Dockerfile live in [gitops-example-app](https://github.com/electrified/gitops-example-app).
Push the app commit to GitHub before building it. The setup script for your
cluster installs the registry and Argo Workflows. Its root Application owns CI.
Install the [shared GitHub repository credentials](01-bootstrap.md#shared-github-repository-credentials)
before building.
Wait for `minikube-ci` or `k3s-ci` to sync:

```sh
kubectl --context minikube -n argocd get applications
kubectl --context minikube -n argo get workflowtemplate/read-later-build
```

From the app checkout, build a commit:

```sh
revision=$(git rev-parse HEAD)
argo submit -n argo --from workflowtemplate/read-later-build \
  -p revision="$revision" --watch
```

The `argo` CLI uses your current kubeconfig context. Use `k3s-server` instead
of `minikube` in the `kubectl` commands when working with K3s.

The workflow generates a version tag such as `v20261221093015`. To choose one,
pass `-p version=1.2.3` when submitting, or enter `version` in the Workflows UI.

The Workflow checks out the commit, runs the Go tests in the `test` step, then
builds and pushes the commit SHA, version, and `latest` tags to the cluster's
registry. The build checks out the exact commit that passed the tests.
Each build moves `latest` to its image. The Workflow outputs the version and
image reference with its digest, such as `localhost:5000/read-later@sha256:...`.
The builder uses host networking so it can reach the registry at `localhost:5000`.

In `clusters/k3s/example/kustomization.yaml`, set `newTag` to the Workflow's
`version` output. On Minikube, replace `newTag` with the Workflow's `digest`.

```yaml
images:
  - name: localhost:5000/read-later
    digest: sha256:...
```

Use a fresh version tag for each build so previous releases stay available for
rollback. To enable the app,
add `- ../optional-apps` under `resources` in
`clusters/<cluster>/apps/kustomization.yaml`, then commit and push. Argo CD
deploys the image:

```sh
kubectl --context minikube -n example rollout status deployment/read-later --timeout=5m
kubectl --context minikube -n example port-forward svc/read-later 8080:80
```

Open <http://localhost:8080>. The app stores its links on a 1 GiB PVC. Keep one
replica and back up the volume if its data matters. Later releases only change
the image tag or digest in Git. Reverting that edit rolls back while the earlier image
remains in the registry.

The Workflow reads the source using the shared `github-git-credentials` Secret.

## Inspect test results and workspace

Both build workflows show separate `test` and `build` steps in the workflow
graph. A failed test prevents the image build from starting. Open the failed
step in the Workflows UI, then open its output artifacts or enable the artifact
nodes in the graph.

| Artifact | Contents |
| --- | --- |
| `test-log` | Test output, including failing test names and stack traces |
| `test-report` | BeadyEye's Gradle HTML report. Open `index.html` to see test results by class and method. |
| `junit-results` | BeadyEye's JUnit XML files for use in other test-reporting tools |
| `workspace` | Downloadable `workspace.tar.gz` of the checkout and test outputs |
| `main-logs` | Archived container logs, including the BuildKit output on the build step |

Gradle generates HTML and XML reports once tests execute. If compilation or
dependency resolution fails before tests run, inspect `test-log` and the
workspace instead. The reading-list workflow provides verbose Go test output
in `test-log`. The workspace archive excludes Git metadata and the local Gradle
cache. Dockerfile commands still run inside BuildKit, so their internal filesystem
is separate from the archived test workspace.

Argo supports text and HTML previews and browsing uncompressed directory
artifacts. Argo's HTML previews disable JavaScript. Download and extract the
workspace to open the full interactive Gradle report locally at
`build/reports/tests/test/index.html`.
See [artifact visualization](https://argo-workflows.readthedocs.io/en/latest/artifact-visualization/).

For a quick look at the logs from the CLI:

```sh
argo logs -n argo WORKFLOW_NAME
```

### Artifact storage

The CI Application deploys a dedicated S3-compatible artifact service in the
`argo` namespace, backed by a 10 GiB PVC. The service is available within the
cluster and uses the `ci-artifact-credentials` Secret. Each workflow execution
has its own artifact prefix. The artifacts persist after the build pod exits.

The setup scripts install the encrypted artifact credential along with the GitHub
credentials. On an existing K3s cluster, apply it before syncing these changes:

```sh
set -o pipefail
sops --decrypt clusters/k3s/secrets/argo/ci-artifact-credentials.enc.yaml | \
  kubectl --context k3s-server apply -f -
```

Commit and push the configuration changes, then wait for the artifact service
to be ready before submitting a new workflow:

```sh
kubectl --context k3s-server -n argo rollout status deployment/ci-artifacts --timeout=5m
kubectl --context k3s-server -n argocd get application k3s-ci
```

For Minikube, substitute `clusters/minikube/`, `--context minikube` and
`minikube-ci`. Completed workflow artifacts are retained in the bucket. Delete
old artifacts when they are no longer needed to reclaim storage.
