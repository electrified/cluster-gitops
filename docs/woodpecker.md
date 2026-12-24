# Woodpecker builds

Woodpecker can build BeadyEye and the reading-list app alongside Argo
Workflows. Both app repositories use `.woodpecker.yaml` at their root. The
pipelines run on pushes to `main` and manual runs of `main`.

| Repository | Test command | Image repository |
| --- | --- | --- |
| `electrified/beadyeye` | `./gradlew --no-daemon --console=plain --stacktrace test` | `beadyeye` |
| `electrified/gitops-example-app` | `go test -v ./...` | `read-later` |

After tests pass, rootless BuildKit builds the repository's Dockerfile and
pushes a `woodpecker-<commit>` tag through the registry's in-cluster Service.
The build log prints `localhost:5000/<image>@sha256:...` for promotion using the
same cluster overlays as the Argo Workflows builds. The separate tag lets both
build systems publish to the same repository without conflicting tags.

## Enable Woodpecker on one cluster

1. Choose a Woodpecker HTTPS URL and create a GitHub **OAuth App** with the
   callback URL `https://<woodpecker-host>/authorize`. Use a GitHub account with
   admin access to both repositories so Woodpecker can register webhooks.
   See [Woodpecker's GitHub configuration](https://woodpecker-ci.org/docs/administration/configuration/forges/github).
2. Configure the Secret below. Set `host` to the Woodpecker URL, `admin` to
   your GitHub username, and fill in the OAuth client ID and secret. Generate a
   random shared agent secret with `openssl rand -hex 32`.
3. Add `- ../../../base/woodpecker` under `resources` in the selected cluster's
   `apps/kustomization.yaml`. Commit and push the GitOps changes and each app's
   `.woodpecker.yaml`. The Argo CD Application installs the official Helm chart
   with a server, persistent SQLite storage, and one Kubernetes agent.
4. Route your HTTPS hostname to `woodpecker-server` Service port `80` in the
   `woodpecker` namespace. GitHub needs to reach this URL for push builds. Only
   the HTTP Service port is needed at the ingress. The agent uses the separate
   gRPC port inside the cluster.
5. Sign in and activate `electrified/beadyeye` and
   `electrified/gitops-example-app`. Leave the pipeline path at its default.
   Enable push events and leave pull request events disabled for these builds.
   Start a manual run on `main` and check the image digest in the build log.

### Install the OAuth and agent Secret

After [configuring SOPS](01-bootstrap.md#configure-sops-and-age), run from the
GitOps checkout. For Minikube, set `cluster=minikube` and `context=minikube`.
For K3s, use the context name from your kubeconfig.

```sh
(
  set -e
  set -o pipefail
  umask 077
  cluster=k3s
  context=k3s-server
  path="clusters/$cluster/secrets/woodpecker/woodpecker-config"
  mkdir -p "$(dirname "$path")"
  cp config/woodpecker/woodpecker-config.example.yaml "$path.plain.yaml"
  "${EDITOR:-vi}" "$path.plain.yaml"
  sops --encrypt --filename-override "$path.enc.yaml" "$path.plain.yaml" > "$path.enc.yaml"
  rm "$path.plain.yaml"
  kubectl --context "$context" create namespace woodpecker --dry-run=client -o yaml | \
    kubectl --context "$context" apply -f -
  sops --decrypt "$path.enc.yaml" | kubectl --context "$context" apply -f -
)
```

Commit the encrypted Secret for cluster recovery. The bootstrap script restores
it from the cluster's `secrets/woodpecker/` directory.

## Inspect a failed run

Open the failing step in Woodpecker to see its logs. The pipeline also packages
the workspace on failure. For BeadyEye, the archive contains any Gradle HTML and
JUnit XML generated under `build/reports/tests/test` and
`build/test-results/test`. Open the extracted HTML report locally.

The upload step uses the cluster's [CI artifact service](03-build-pipeline.md#artifact-storage).
Create a private bucket named `woodpecker-artifacts` there and an S3 identity
scoped to that bucket with upload permissions. In each Woodpecker repository's
**Settings → Secrets**, add its `artifact_access_key` and `artifact_secret_key`.
Enable them for push and manual events and limit them to the S3 plugin image.
These credentials are only needed for workspace uploads. Use an authorized S3
client to download `<repository>/<pipeline-number>/workspace.tar.gz` from that
bucket after a failed run.
