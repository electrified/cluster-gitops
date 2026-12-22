# Build and deploy beadyeye

The shared CI Application installs `beadyeye-build` in both clusters. Its source
repo is [beadyeye](https://github.com/electrified/beadyeye); push its Dockerfile
and Helm chart changes before building or enabling the app. From that repo:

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

The Argo CD Application renders the Helm chart from the beadyeye repository.
The shared Application supplies the local registry, disables ingress, and uses
an existing `github-token-secret`; the cluster overlays supply the image digest
and K3s storage class.

Create an encrypted Kubernetes Secret for each cluster before enabling the app.
Configure `.sops.yaml` as described in [bootstrap](01-bootstrap.md), then:

```sh
mkdir -p clusters/minikube/secrets
cp config/beadyeye-secret.example.yaml clusters/minikube/secrets/beadyeye.plain.yaml
${EDITOR:-vi} clusters/minikube/secrets/beadyeye.plain.yaml
sops --encrypt --filename-override clusters/minikube/secrets/beadyeye.enc.yaml \
  clusters/minikube/secrets/beadyeye.plain.yaml > clusters/minikube/secrets/beadyeye.enc.yaml
rm clusters/minikube/secrets/beadyeye.plain.yaml
scripts/setup.sh
```

For K3s, use `clusters/k3s/secrets/beadyeye.enc.yaml` and
`scripts/setup-k3s.sh k3s-server`. Setup decrypts and applies the Secret before
Argo CD syncs; only the encrypted file belongs in Git. To rotate the token,
edit the encrypted file with `sops` and rerun setup. The chart's old
`helm/secrets.enc.yaml` is not read by Argo CD.

In `clusters/<cluster>/beadyeye-app/kustomization.yaml`, replace
`replace-after-build` with the workflow's `sha256:...` digest:

```yaml
- op: replace
  path: /spec/source/helm/valuesObject/beadyeye/image/digest
  value: sha256:...
```

Add `- ../beadyeye-app` under `resources` in that cluster's
`apps/kustomization.yaml`, then commit and push. This enables beadyeye and its
MongoDB database without enabling the reading-list example. To check it:

```sh
kubectl --context minikube -n beadyeye rollout status deployment/minikube-beadyeye-mongodb --timeout=5m
kubectl --context minikube -n beadyeye rollout status deployment/minikube-beadyeye --timeout=5m
kubectl --context minikube -n beadyeye port-forward svc/minikube-beadyeye 8080:80
```

Open <http://localhost:8080>. Both the Git checkout data and MongoDB use 1 Gi
PVCs. Back up those volumes before replacing a cluster. Build and promote an
image in each cluster separately; the registries are independent. For K3s,
replace `minikube-beadyeye` in the commands with `k3s-beadyeye`.
