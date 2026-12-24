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

## Run privately from the CLI

Use Woodpecker CLI 3.21.0 to run either pipeline directly on Kubernetes. The
CLI creates the build pods using your current kubeconfig context and streams
their logs in your terminal. This mode needs access to the Kubernetes API and
outbound GitHub access from the cluster. It requires no Woodpecker server,
OAuth app, webhook, or public ingress. Argo Workflows remains available for
builds submitted through its UI and CLI. [Woodpecker CLI release](https://github.com/woodpecker-ci/woodpecker/releases/tag/v3.21.0)

Check your current context and create the build namespace if needed. Cluster
bootstrap already creates this namespace.

```sh
kubectl config current-context
kubectl create namespace woodpecker --dry-run=client -o yaml | kubectl apply -f -
```

Run the following from either app checkout with a pushed `main` commit checked
out. For the reading-list app, set `repo=electrified/gitops-example-app` and
`private=false`. For BeadyEye, the example reuses the existing read-only GitHub
credential from the K3s GitOps checkout. Adjust `credentials` for your checkout
location and cluster.

```bash
(
  set -e
  repo=electrified/beadyeye
  private=true
  if [ "$private" = true ]; then
    credentials=../cluster-gitops/clusters/k3s/secrets/argo/github-git-credentials.enc.yaml
    CI_NETRC_USERNAME=$(sops --decrypt --extract '["stringData"]["username"]' "$credentials")
    CI_NETRC_PASSWORD=$(sops --decrypt --extract '["stringData"]["password"]' "$credentials")
    export CI_NETRC_USERNAME CI_NETRC_PASSWORD CI_NETRC_MACHINE=github.com
  fi
  woodpecker-cli exec --backend-engine kubernetes \
    --backend-k8s-namespace woodpecker --backend-k8s-storage-rwx=false \
    --repo "$repo" --repo-private "$private" \
    --repo-clone-url "https://github.com/$repo.git" \
    --commit-branch main --commit-ref refs/heads/main \
    --commit-sha "$(git rev-parse HEAD)" \
    --pipeline-event manual --pipeline-number "$(date +%s)" \
    .woodpecker.yaml
)
```

The CLI loads the pipeline YAML from your checkout. The pods clone the pushed
commit from GitHub. Use a trusted local checkout and check the digest printed
by the build before promoting it.

## Enable the private server UI

The chart uses a `ClusterIP` Service. Access the UI through a local port-forward.
The OAuth callback is a browser redirect and can use the same loopback address.
Repository activation has a separate prerequisite. Woodpecker registers a
webhook when activating a GitHub repository, and GitHub rejects loopback
webhook URLs. If you use an approved relay, it must accept the GitHub webhook
and forward `/api/hook` with its original query string to Woodpecker. The UI
and OAuth callback can stay private. Use the CLI setup above if you have no
webhook endpoint and want to build directly from GitHub.
[GitHub loopback OAuth](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#loopback-redirect-urls) · [GitHub webhook restrictions](https://docs.github.com/en/webhooks/testing-and-troubleshooting-webhooks/troubleshooting-webhooks#url-host-localhost-is-not-supported)

1. Create a GitHub **OAuth App** with homepage `http://127.0.0.1:8000` and
   callback URL `http://127.0.0.1:8000/authorize`. Use a GitHub account with
   admin access to both repositories so Woodpecker can register webhooks.
   See [Woodpecker's GitHub configuration](https://woodpecker-ci.org/docs/administration/configuration/forges/github).
2. Configure the Secret below. Keep `host` at the loopback URL and set
   `webhook-host` to the relay's HTTPS base URL, without `/api/hook`. Set
   `admin` to your GitHub username, fill in the OAuth client ID and secret, and
   generate a random shared agent secret with `openssl rand -hex 32`.
3. Add `- ../../../base/woodpecker` under `resources` in the selected cluster's
   `apps/kustomization.yaml`. Commit and push the GitOps changes and each app's
   `.woodpecker.yaml`. The Argo CD Application installs the official Helm chart
   with a server, persistent SQLite storage, and one Kubernetes agent.
4. From a terminal on the machine running your browser, forward the UI and open
   `http://127.0.0.1:8000`:

   ```sh
   kubectl -n woodpecker port-forward --address 127.0.0.1 svc/woodpecker-server 8000:80
   ```

5. Sign in and activate `electrified/beadyeye` and
   `electrified/gitops-example-app`. Leave the pipeline path at its default.
   Leave pull request events disabled for these builds. For a manual-only
   setup, disable push events under repository hook settings. Start a manual
   run on `main` and check the image digest in the build log.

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

Read the failing step's logs in your terminal or in the Woodpecker UI. With
artifact uploads enabled, the pipeline packages the workspace on failure.
For BeadyEye, the archive contains any Gradle HTML and
JUnit XML generated under `build/reports/tests/test` and
`build/test-results/test`. Open the extracted HTML report locally.

The upload step uses the cluster's [CI artifact service](03-build-pipeline.md#artifact-storage).
Create a private bucket named `woodpecker-artifacts` there and an S3 identity
scoped to that bucket with upload permissions. The pipeline expects
`artifact_access_key` and `artifact_secret_key` when uploads are enabled.

- For CLI runs, pass `--env WOODPECKER_UPLOAD_ARTIFACTS=true` and
  `--secrets-file /path/to/woodpecker-secrets.yaml` before `.woodpecker.yaml`.
  The secrets file is a YAML mapping from the two secret names to their values.
  Keep it outside Git and restrict its file permissions.
- For the server, set `WOODPECKER_ENVIRONMENT` to
  `WOODPECKER_UPLOAD_ARTIFACTS:true` once both activated repositories have the
  two S3 credentials in **Settings → Secrets**. Enable the credentials for
  push and manual events and limit them to the S3 plugin image.

Use an authorized S3 client to download
`<repository>/<pipeline-number>/workspace.tar.gz` from that bucket after a failed
run.
