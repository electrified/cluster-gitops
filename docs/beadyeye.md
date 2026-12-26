# Build and deploy beadyeye

The shared CI Application installs `beadyeye-build` in both clusters. Its source
repo is [beadyeye](https://github.com/electrified/beadyeye); push its Dockerfile
and Helm chart changes before building or enabling the app.

## Private repository credentials

Follow the [shared GitHub repository credentials setup](01-bootstrap.md#shared-github-repository-credentials)
once for each cluster. The BeadyEye build and Argo CD use the same repository
credentials as the other GitHub repositories. The chart's runtime
`github-token-secret` is configured in the deployment section below.

## Build the image

After the workflow template has synced and the credentials are installed,
run from the BeadyEye repository:

```sh
revision=$(git rev-parse HEAD)
argo submit -n argo --from workflowtemplate/beadyeye-build \
  -p revision="$revision" --watch
```

The `argo` CLI uses your current kubeconfig context. The workflow pushes the
commit SHA, a generated version, and `latest` to that cluster's registry, then
prints `localhost:5000/beadyeye@sha256:...`. Pass `-p version=1.2.3` to choose
a version. You can also submit `beadyeye-build` from the Workflows UI described
in the [README](../README.md).

The workflow runs `./gradlew test` in a dedicated step. Open the test node
in Argo Workflows to inspect its Gradle HTML report, JUnit XML, test log and
downloadable workspace, even after a test failure. See
[inspect test results and workspace](03-build-pipeline.md#inspect-test-results-and-workspace)
for the artifact storage setup and instructions.

## Deploy the app

The Argo CD Application renders the Helm chart from the beadyeye repository.
The shared Application supplies the local registry, disables ingress, and uses
an existing `github-token-secret`; the cluster overlays supply the image tag
and K3s storage class.

Create an encrypted Kubernetes Secret for each cluster before enabling the app.
Follow the [SOPS and age setup](01-bootstrap.md#configure-sops-and-age) if you
have not done so already, then:

```sh
mkdir -p clusters/minikube/secrets/beadyeye
cp config/beadyeye/github-token-secret.example.yaml clusters/minikube/secrets/beadyeye/github-token-secret.plain.yaml
${EDITOR:-vi} clusters/minikube/secrets/beadyeye/github-token-secret.plain.yaml
sops --encrypt --filename-override clusters/minikube/secrets/beadyeye/github-token-secret.enc.yaml \
  clusters/minikube/secrets/beadyeye/github-token-secret.plain.yaml > clusters/minikube/secrets/beadyeye/github-token-secret.enc.yaml
rm clusters/minikube/secrets/beadyeye/github-token-secret.plain.yaml
scripts/setup.sh
```

For K3s, use `clusters/k3s/secrets/beadyeye/github-token-secret.enc.yaml` and
`scripts/setup-k3s.sh k3s-server`. Setup decrypts and applies the Secret before
Argo CD syncs; only the encrypted file belongs in Git. To rotate the token,
edit the encrypted file with `sops` and rerun setup. The chart's old
`helm/secrets.enc.yaml` is not read by Argo CD.

In `clusters/<cluster>/beadyeye/kustomization.yaml`, set the image tag to the
workflow's `version` output from that cluster.

```yaml
- op: replace
  path: /spec/source/helm/valuesObject/beadyeye/image/tag
  value: v20261226224418
```

Add `- ../beadyeye` under `resources` in that cluster's
`apps/kustomization.yaml`, then commit and push. This enables beadyeye and its
MongoDB database without enabling the reading-list example. To check it:

```sh
kubectl --context minikube -n beadyeye rollout status deployment/beadyeye-mongodb --timeout=5m
kubectl --context minikube -n beadyeye rollout status deployment/beadyeye --timeout=5m
kubectl --context minikube -n beadyeye port-forward svc/beadyeye 8080:80
```

On Minikube, open <http://localhost:8080>. On Orinoco, run the rollout checks
with context `orinoco`, then open [BeadyEye over HTTPS](https://beadyeye.cluster.badgerfields.internal).
Use the shared CA from the [cluster access guide](cluster-access.md#trust-orinocos-https-services).

Both the Git checkout data and MongoDB use 1 Gi PVCs. Back up those volumes
before replacing a cluster. Build and promote an image in each cluster
separately because each cluster has its own registry.

## Migrate an installation with prefixed resource names

The Helm release name is `beadyeye` on both clusters. The new deployments use
the `beadyeye-pvc` and `beadyeye-mongodb-pvc` claims. Existing installations
with `k3s-` or `minikube-` claims need a storage cutover before syncing the rename.

Pause automated sync for the root and BeadyEye Applications during the cutover.
Scale down the old BeadyEye deployment before its MongoDB deployment and wait
for both sets of pods to stop. Back up both volumes and restore their contents
to the new claims before starting the new deployments. On Orinoco, remove the
old ingress when switching traffic so only one route serves the hostname.
Keep the old claims until you have verified the app and its data, then remove
the old workloads and resume automated sync.
