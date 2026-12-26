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

On K3s, the Woodpecker overlay routes the UI through Traefik at
`https://woodpecker.cluster.badgerfields.internal`. Orinoco's BIND wildcard
resolves the hostname to the LAN address `192.168.1.9`. The in-cluster agent
uses Woodpecker's `ClusterIP` Service for gRPC.

GitHub repository activation requires a separate webhook endpoint. An approved
relay must forward `/api/hook` with its original query string. The browser can
reach the OAuth callback on the LAN. GitHub needs to reach only the webhook
endpoint. The CLI setup remains available for direct GitHub builds without a
webhook endpoint. [GitHub webhook restrictions](https://docs.github.com/en/webhooks/testing-and-troubleshooting-webhooks/troubleshooting-webhooks#url-host-localhost-is-not-supported)

1. Create a GitHub **OAuth App** with homepage
   `https://woodpecker.cluster.badgerfields.internal` and callback
   `https://woodpecker.cluster.badgerfields.internal/authorize`. Use a GitHub
   account with admin access to both repositories. [Woodpecker's GitHub configuration](https://woodpecker-ci.org/docs/administration/configuration/forges/github)
2. Install the OAuth and agent Secret below. Set `admin` to your GitHub
   username and fill in the OAuth client ID and secret. Generate a random
   shared agent secret with `openssl rand -hex 32`. The K3s overlay sets the
   server URL, so the example's `host` entry is only used with the shared base.
   Set `webhook-host` to the approved relay's HTTPS base URL if using GitHub
   repository activation.
3. The `orinoco-internal-ca` ClusterIssuer issues and renews the hostname
   certificate in `woodpecker-tls`, which Traefik serves. Wait for the
   certificate and import the [shared Orinoco CA](cluster-access.md#trust-orinocos-https-services)
   if your browser does not already trust it:

   ```sh
   kubectl --context orinoco -n woodpecker wait --for=condition=Ready \
     certificate/woodpecker-tls --timeout=2m
   ```

4. Add `- ../woodpecker` under `resources` in
   `clusters/k3s/apps/kustomization.yaml`. Commit and push the GitOps changes
   and each app's `.woodpecker.yaml`. Argo CD installs the server, persistent
   SQLite storage, and one Kubernetes agent. Open the LAN URL once they roll out.
5. After configuring the webhook endpoint, sign in and activate `electrified/beadyeye` and
   `electrified/gitops-example-app`. Leave the pipeline path at its default.
   Leave pull request events disabled for these builds. For a manual-only
   setup, disable push events under repository hook settings. Start a manual
   run on `main` and check the image digest in the build log.

For port-forward access on another cluster, include `../../../base/woodpecker`
in that cluster's app resources instead, keep `host: http://127.0.0.1:8000`
in the Secret, and use `http://127.0.0.1:8000/authorize` as the OAuth callback.
Open the loopback URL while the port-forward is running:

```sh
kubectl -n woodpecker port-forward --address 127.0.0.1 svc/woodpecker-server 8000:80
```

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
  context=orinoco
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
