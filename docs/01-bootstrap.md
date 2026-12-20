# 1. Bootstrap an existing Kubernetes cluster

## Inventory and configuration

The static YAML under `bootstrap/minikube/` and `clusters/minikube/` defines desired
state. Edit repository URLs and branches in the root and child Applications;
review the image pins, resource requests and storage class directly in YAML.
Inspect the cluster using ordinary Kubernetes commands:

```sh
kubectl --context minikube version
kubectl --context minikube get nodes -o wide
kubectl --context minikube get storageclass,ingressclass
kubectl --context minikube get pods -A
```

Record architecture, networking, DNS, storage and existing controllers. Existing
Argo CD installations must be reconciled with their original install method
before adopting them; do not install competing controllers over existing releases.

Select compatible release versions from upstream release notes. No version is
chosen automatically from a floating `stable` or `latest` channel. Workflows is
enabled by the root Application. Inspect the selected Helm chart before setup:

```sh
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update
helm show values argo/argo-workflows --version 2.0.22
```

Review its `singleNamespace`, CRD, client authentication and Service settings
against `clusters/minikube/apps/workflows.yaml`. The [chart documentation](https://github.com/argoproj/argo-helm/tree/main/charts/argo-workflows)
includes version-specific CRD installation and Argo CD compatibility instructions.
Archive required charts/images externally if recovery must work offline.

## Argo CD version

`scripts/setup.sh` applies the official installation manifest from the pinned
`v3.6.7` release URL. To upgrade, review the upstream release and change that URL.
The script requires network access to fetch it. For offline recovery, archive the
manifest and required images independently and use the local manifest path.

## Restore secrets

Use SOPS with age. Store the private age key in a password manager or independent
backup, never in Git. Copy `config/sops.example.yaml` to `.sops.yaml` at the
repository root and configure your **public** age recipient
and `encrypted_regex: '^(data|stringData)$'`. Store encrypted Kubernetes Secret
manifests under `clusters/minikube/secrets/*.enc.yaml`, outside Argo CD source paths.
Create/edit them with `sops`; do not save plaintext to the repository.

| Namespace | Secret | Contents |
| --- | --- | --- |
| argocd | cluster-gitops-repository | Read-only Git repository credential, if private |
| registry | registry-tls | TLS certificate chain and private key (`kubernetes.io/tls`) |
| registry | registry-htpasswd | Bcrypt password file under `htpasswd` |
| example | registry-pull | Docker config under `.dockerconfigjson` (`kubernetes.io/dockerconfigjson`) |
| argo | registry-push | Optional CI Docker config with push access |

A private HTTPS Git repository Secret uses this shape (encrypt before saving):

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: cluster-gitops-repository
  namespace: argocd
  labels:
    argocd.argoproj.io/secret-type: repository
type: Opaque
stringData:
  type: git
  url: https://github.com/electrified/cluster-gitops.git
  username: YOUR_READ_ONLY_IDENTITY
  password: YOUR_READ_ONLY_TOKEN
```

Use a scoped identity. For SSH, use `sshPrivateKey` and configure verified host
keys through Argo CD's known-hosts configuration. Match the repository URL exactly.
See [private repositories](https://argo-cd.readthedocs.io/en/stable/user-guide/private-repositories/).

Create the namespaces and apply each encrypted Secret explicitly before setup:

```sh
kubectl --context minikube apply -f bootstrap/minikube/namespaces.yaml
set -o pipefail
sops --decrypt clusters/minikube/secrets/repository.enc.yaml | kubectl --context minikube apply -f -
```

Use your actual encrypted filename and repeat for each Secret. Skip decryption
if you use a public repository and have no secrets yet. Repeat these commands for
rotation. The setup script does not restore secrets automatically. Store the age
key independently and keep decrypted content out of Git.

## Bootstrap and access

Commit and push the static YAML and scripts before running:

```sh
scripts/setup.sh
kubectl --context minikube -n argocd get applications
kubectl --context minikube -n argocd port-forward svc/argocd-server 8443:443
```

The script creates namespaces, applies the pinned Argo CD manifest, waits for the
Application CRD and core controllers, then applies the root Application. Each
`kubectl` command uses the chosen context. It defaults to `minikube`; run
`scripts/setup.sh CONTEXT` to select another context without changing your current
one. The YAML paths remain `bootstrap/minikube/` and `clusters/minikube/`.

The root watches `clusters/minikube/apps`. Inspect child Application sync/health
and workload rollouts separately; creating the root does not mean its children
are ready. If repository credentials are missing, apply the Secret and Argo CD
will retry reconciliation.

Open <https://localhost:8443>. Use a matching Argo CD CLI to retrieve the initial
password (`argocd --kube-context minikube admin initial-password -n argocd`), change it
and configure trusted TLS/authentication before exposing the UI. See [official
setup](https://argo-cd.readthedocs.io/en/stable/getting_started/).

Root and infrastructure Applications use the default project and can manage
cluster resources. Protect this repository and restrict Argo CD access. Add
workload AppProjects with explicit sources/destinations/resource permissions
before accepting less-trusted application repositories. Automatic pruning and
cascading deletion finalizers are deliberately absent during initial setup.
