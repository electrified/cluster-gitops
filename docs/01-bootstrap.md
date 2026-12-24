# 1. Bootstrap a cluster

## Inventory and configuration

The shared YAML under `base/` and `bootstrap/base/` defines the common setup.
The overlays under `clusters/<cluster>/` and `bootstrap/<cluster>/` select
Minikube or K3s. Edit repository URLs and branches in the shared Applications;
review image pins, resource requests and storage classes in the base and
overlays. Inspect the cluster using ordinary Kubernetes commands:

```sh
kubectl --context minikube version
kubectl --context minikube get nodes -o wide
kubectl --context minikube get storageclass,ingressclass
kubectl --context minikube get pods -A
```

Use `k3s-server` in place of `minikube` when working with K3s.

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
against `base/apps/workflows.yaml`. The [chart documentation](https://github.com/argoproj/argo-helm/tree/main/charts/argo-workflows)
includes version-specific CRD installation and Argo CD compatibility instructions.
Archive required charts/images externally if recovery must work offline.

## Argo CD version

The setup scripts apply the official installation manifest from the pinned
`v3.6.7` release URL. To upgrade, review the upstream release and change that URL.
The script requires network access to fetch it. For offline recovery, archive the
manifest and required images independently and use the local manifest path.

## Restore secrets

### Configure SOPS and age

SOPS encrypts the sensitive values in Kubernetes Secret YAML files so that
you can commit them to Git. Age provides the encryption key pair. The public
key (recipient) lets you encrypt secrets, and the private key (identity) lets
you decrypt them. You only need to set up the key pair once and can use it for
both Minikube and K3s.

**1. Check the tools on your workstation**

Run these commands on the machine where you run the cluster setup scripts:

```sh
sops --version
age-keygen --version
```

If either command is missing, install [SOPS](https://getsops.io/docs/installation/)
and [age](https://github.com/FiloSottile/age#installation).

**2. Create your age key pair**

On Linux, SOPS looks for the age private key in
`${XDG_CONFIG_HOME:-$HOME/.config}/sops/age/keys.txt` by default. Create the key
there if you do not already have one:

```sh
age_dir="${XDG_CONFIG_HOME:-$HOME/.config}/sops/age"
mkdir -p "$age_dir"
chmod 700 "$age_dir"
if [ ! -f "$age_dir/keys.txt" ]; then
  age-keygen -o "$age_dir/keys.txt"
fi
chmod 600 "$age_dir/keys.txt"
```

Back up `keys.txt` in your password manager or another independent, secure
backup. Losing the private key means losing access to the secrets encrypted
with it. Keep this file outside the Git repository. If you already have an
age identity that protects existing secrets, retain it.

Print the public recipient using the following command. It displays only the
public key, which begins with `age1`:

```sh
age-keygen -y "$age_dir/keys.txt"
```

**3. Configure the Git repository**

From the root of `cluster-gitops`, copy the example configuration if needed,
then open it in your editor:

```sh
[ -f .sops.yaml ] || cp config/sops.example.yaml .sops.yaml
${EDITOR:-vi} .sops.yaml
```

Replace `age1REPLACE_WITH_PUBLIC_RECIPIENT` with the full public recipient
printed in step 2. Your file should have this structure:

```yaml
creation_rules:
  - path_regex: clusters/[^/]+/secrets/.*\.enc\.yaml$
    encrypted_regex: '^(data|stringData)$'
    age: age1REPLACE_WITH_PUBLIC_RECIPIENT
```

- `path_regex` matches encrypted Secret files such as
  `clusters/minikube/secrets/argo/github-git-credentials.enc.yaml`.
- `encrypted_regex` encrypts values under the Kubernetes Secret fields `data`
  and `stringData`. Fields such as the Secret name and namespace stay readable.
- `age` identifies the public key used to encrypt each new file.

You can commit `.sops.yaml` to Git with the public recipient in it. If you
already have a configured recipient, keep it unless you intend to change the
keys used by the encrypted files.

**4. Test encryption and decryption**

Run this from the repository root to test with the example credentials, which
contain placeholders only:

```sh
set -o pipefail
sops --encrypt --filename-override clusters/minikube/secrets/argo/test.enc.yaml \
  config/argo/github-git-credentials.example.yaml | \
  sops --decrypt --input-type yaml --output-type yaml /dev/stdin
```

`config/argo/github-git-credentials.example.yaml` is the existing input file.
The `--filename-override` argument tells SOPS which encryption rule to use.
`clusters/minikube/secrets/argo/test.enc.yaml` is a hypothetical filename for this
test, so neither the file nor its directory needs to exist. The encrypted
output flows directly into the decryption command through the pipe.

You should see the original example Secret with its placeholder username and
password. If SOPS cannot find your private key, check the path in step 2. For a
key stored elsewhere, export `SOPS_AGE_KEY_FILE` with its full path before
running SOPS or the setup scripts.

SOPS is now ready to use. Store encrypted Kubernetes Secret manifests under
`clusters/<cluster>/secrets/<namespace>/*.enc.yaml`, outside Argo CD source paths. The setup
scripts decrypt these files on your workstation and pass them to Kubernetes.
The [shared GitHub repository credentials setup](#shared-github-repository-credentials)
creates the appropriate secrets directory and encrypted files when you supply
your GitHub credentials.
For recovery on a new machine, restore `keys.txt` to the same location before
running setup.

### Configure the cluster secrets

| Namespace | Secret | Contents |
| --- | --- | --- |
| argo | github-git-credentials | Shared GitHub credential for build workflows |
| argocd | github-git-credentials | Shared GitHub credential template for Argo CD |
| argo | ci-artifact-credentials | Access to persistent workflow logs, test reports and workspace archives |
| beadyeye | github-token-secret | GitHub API token for the BeadyEye chart |

### Shared GitHub repository credentials

Create a GitHub fine-grained personal access token for the repositories you
want the cluster to access, with **Contents: Read-only** permission. Select
all repositories for the relevant resource owner if you want the token to
cover future repositories too.

Use the same GitHub username and token in the two Secret examples. Kubernetes
Secrets are namespace-scoped, so Argo Workflows and Argo CD each need a copy
of the shared credential. Both Secrets are named `github-git-credentials`
and stored in directories matching their namespaces. Both build workflows
reference the Secret in `argo`. The credential template in `argocd`
matches all repository URLs beginning with `https://github.com/`, including
the root GitOps repository and the BeadyEye Helm chart. GitHub grants access
according to the token's repository permissions.

Run the following from the cluster-gitops repository after configuring SOPS:

```sh
(
  set -e
  cluster=k3s # Use k3s for K3s.
  for namespace in argo argocd; do
    mkdir -p "clusters/$cluster/secrets/$namespace"
    path="clusters/$cluster/secrets/$namespace/github-git-credentials"
    cp "config/$namespace/github-git-credentials.example.yaml" "$path.plain.yaml"
    "${EDITOR:-vi}" "$path.plain.yaml"
    sops --encrypt --filename-override "$path.enc.yaml" "$path.plain.yaml" > "$path.enc.yaml"
    rm "$path.plain.yaml"
  done
)
```

For a fresh cluster, the setup scripts create the namespaces and apply all
encrypted Secrets automatically. For an existing cluster, install or update
the shared GitHub credentials directly:

```sh
set -o pipefail
sops --decrypt clusters/k3s/secrets/argo/github-git-credentials.enc.yaml | kubectl --context orinoco apply -f -
sops --decrypt clusters/k3s/secrets/argocd/github-git-credentials.enc.yaml | kubectl --context orinoco apply -f -
```

For K3s, use `clusters/k3s/secrets/` and `--context k3s-server`. Commit only
the encrypted files. To rotate the token, edit both encrypted files with
`sops` and reapply them.

If the cluster previously used repository-specific Argo CD credentials,
remove those credentials after installing the shared template. Credentials
configured directly on a repository take precedence over the shared template.
See [Argo CD credential templates](https://argo-cd.readthedocs.io/en/stable/user-guide/private-repositories/#credential-templates).
If you already applied the previous `github-repo-creds` Secret, remove it from
the `argocd` namespace after applying the renamed `github-git-credentials`
Secret.

For other Git hosts, configure a matching credential template for their URLs.
For SSH credentials, configure the verified host keys in Argo CD as well.

The chart's runtime GitHub API token is configured in the
[BeadyEye deployment guide](beadyeye.md#deploy-the-app).

## Bootstrap and access

Commit and push the static YAML and scripts before running:

```sh
scripts/setup.sh
kubectl --context minikube -n argocd get applications
kubectl --context minikube -n argocd port-forward svc/argocd-server 8443:443
```

For K3s, follow [K3s setup](k3s-registry.md) and run
`scripts/setup-k3s.sh k3s-server`. Each setup script creates namespaces,
applies the pinned Argo CD manifest, then applies the root Application. The root
owns the registry, Workflows, UI and CI Applications. The `setup.sh` argument
names both the Minikube profile and kubeconfig context; it defaults to `minikube`.

The root watches `clusters/<cluster>/apps`. The setup script waits for the
registry, UI, Workflows CRD and CI Application. CI retries until the Workflows
CRD is available. Inspect child Application sync/health and workload rollouts
separately. If repository credentials are missing, apply the Secret and Argo CD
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
