# Orinoco single sign-on

[authentik](https://auth.cluster.badgerfields.internal) is Orinoco's identity provider. Traefik serves it over LAN HTTPS using the [shared Orinoco CA](cluster-access.md#trust-orinocos-https-services).

The authentik Application configures K3s CoreDNS to forward `cluster.badgerfields.internal` to Orinoco's BIND server so pods and browsers can use the same issuer URL.

## Sign in to Argo CD

1. Open [authentik](https://auth.cluster.badgerfields.internal) and sign in as `akadmin` for the initial setup. Retrieve the bootstrap password from the encrypted Secret on a trusted workstation.

   ```sh
   sops --decrypt --extract '["stringData"]["password"]' \
     clusters/k3s/secrets/authentik/authentik-bootstrap.enc.yaml
   ```

2. In the authentik admin interface, create or select your personal user under **Directory → Users**. Add it to `argocd-admins` for administration or `argocd-viewers` for read-only access. Enrol MFA for administrator accounts.
3. Open [Argo CD](https://argocd.cluster.badgerfields.internal), choose **Log in via authentik**, and use your personal account. For the CLI, run `argocd login argocd.cluster.badgerfields.internal --sso` from a workstation that trusts the Orinoco CA.

Keep the local Argo CD admin credentials and the K3s admin kubeconfig available for recovery.

## Sign in to the other apps

Add your personal account to the relevant groups in authentik under **Directory → Groups**.

| Group | Access |
| --- | --- |
| `workflow-viewers` | View workflows and logs in [Argo Workflows](https://argo.cluster.badgerfields.internal). |
| `workflow-operators` | View and submit workflows in the `argo` namespace. Assign only to users trusted to run workloads in that namespace. |
| `app-users` | Open [BeadyEye](https://beadyeye.cluster.badgerfields.internal), [read-later](https://example.cluster.badgerfields.internal), and the [Registry UI](https://registry-ui.cluster.badgerfields.internal). |
| `headlamp-viewers` | View Kubernetes resources in [Headlamp](https://headlamp.cluster.badgerfields.internal) using your own Kubernetes identity. |

Use **Login** in the Workflows UI. The `argo` CLI can still use the Kubernetes context, and the Registry UI uses browser sign-in independently of image pulls and pushes.

Choose **Sign in** in Headlamp. The Orinoco NixOS configuration enables the dedicated `headlamp` issuer, and Kubernetes maps `authentik:headlamp-viewers` to its read-only `view` role. The [Headlamp token login](cluster-access.md#sign-in-to-headlamp) remains available for recovery. Woodpecker uses GitHub OAuth for repository authorization.

## Restore SSO

The K3s bootstrap applies the encrypted authentik and Argo CD OIDC Secrets before the root Application syncs. On a running cluster you can apply just these Secrets from the repository root with the matching age key.

```sh
kubectl --context orinoco create namespace authentik --dry-run=client -o yaml |
  kubectl --context orinoco apply -f -
for secret_file in clusters/k3s/secrets/authentik/*.enc.yaml \
  clusters/k3s/secrets/argocd/authentik-argocd-oidc.enc.yaml \
  clusters/k3s/secrets/argo/authentik-workflows-oidc.enc.yaml \
  clusters/k3s/secrets/headlamp/authentik-headlamp-oidc.enc.yaml
do
  sops --decrypt "$secret_file" | kubectl --context orinoco apply -f - || break
done
```

The Helm chart runs a single PostgreSQL instance on a `local-path` volume. Back up PostgreSQL, the encrypted Secrets, and the Orinoco CA before a rebuild. If the CA is replaced, update the CA in the [authentik Application](../clusters/k3s/authentik/application.yaml), `server.sso.rootCA` in the [K3s overlay](../clusters/k3s/apps/kustomization.yaml), and `k3s-authentication.yaml` in the Orinoco NixOS repo. Sync the changes and restart the Argo CD and Headlamp servers to reload their trust stores.
