# Connecting to an existing K3s cluster

This optional example assumes K3s on NixOS. Replace `admin`, `k3s-server`,
context names and paths with your installation details. Its admin kubeconfig provides the credentials
needed by `kubectl` and Helm.

## Retrieve the kubeconfig

From your local machine, connect to the server and display the kubeconfig:

```sh
ssh -t admin@k3s-server 'sudo cat /etc/rancher/k3s/k3s.yaml'
```

The `-t` option allocates a terminal so `sudo` can prompt for your password.
Copy only the YAML output into a local file, excluding the password prompt
and SSH disconnect message:

```sh
mkdir -p ~/.kube
umask 077
nano ~/.kube/k3s.yaml
chmod 600 ~/.kube/k3s.yaml
```

Keep this file private because it grants full administrator access to the
cluster.

## Configure the cluster context

The standard K3s kubeconfig uses `default` for its cluster, user and context
names. Rename those entries together to avoid collisions with existing
contexts, then change the API endpoint from localhost to the cluster:

```sh
sed -i 's/: default$/: k3s-server/' ~/.kube/k3s.yaml
kubectl --kubeconfig ~/.kube/k3s.yaml config set-cluster k3s-server \
  --server=https://k3s-server:6443
kubectl --kubeconfig ~/.kube/k3s.yaml get nodes
```

## Merge with the existing kubeconfig

Assuming your existing contexts are stored in `~/.kube/config`, back up that
file and merge in the cluster configuration:

```sh
umask 077
cp ~/.kube/config ~/.kube/config.bak
merged=$(mktemp ~/.kube/config.XXXXXX)
KUBECONFIG="$HOME/.kube/config:$HOME/.kube/k3s.yaml" \
  kubectl config view --raw --flatten > "$merged" && \
  mv "$merged" ~/.kube/config
unset KUBECONFIG
```

The `--raw` flag preserves the embedded authentication credentials during
the merge.

Use `kubectx` to select the cluster alongside your existing contexts:

```sh
kubectx
kubectx k3s-server
kubectl get nodes
kubectl get pods -A
```

## Troubleshooting on NixOS

To check Kubernetes directly on the server:

```sh
sudo k3s kubectl get nodes
```

If the remote API connection times out, check that TCP port 6443 is reachable
from your local machine. If the certificate does not include the `k3s-server`
hostname, add `--tls-san=k3s-server` to the existing `services.k3s.extraFlags`
list in the server's NixOS configuration. Add port 6443 to the existing
`networking.firewall.allowedTCPPorts` list if needed, then apply the changes
on the cluster:

```sh
sudo nixos-rebuild switch
```

If the client certificate expires, retrieve a fresh kubeconfig and update
the cluster credentials in your local configuration.

See the [K3s cluster access documentation](https://docs.k3s.io/cluster-access).

## Trust Orinoco's HTTPS services

Cert-manager's `orinoco-internal-ca` ClusterIssuer signs the certificates for
these HTTPS-only LAN endpoints.

| Service | URL |
| --- | --- |
| authentik | <https://auth.cluster.badgerfields.internal> |
| Argo Workflows | <https://argo.cluster.badgerfields.internal> |
| Argo CD | <https://argocd.cluster.badgerfields.internal> |
| BeadyEye | <https://beadyeye.cluster.badgerfields.internal> |
| Registry UI | <https://registry-ui.cluster.badgerfields.internal> |
| Headlamp | <https://headlamp.cluster.badgerfields.internal> |
| Reading-list example | <https://example.cluster.badgerfields.internal> |
| Woodpecker | <https://woodpecker.cluster.badgerfields.internal> |

BeadyEye, the example app, and Woodpecker serve HTTPS once their deployments
are enabled. Orinoco's BIND wildcard already resolves these names to Traefik.

Export the public CA certificate once per browser trust store:

```sh
kubectl --context orinoco -n cert-manager get secret woodpecker-ca \
  -o jsonpath='{.data.tls\.crt}' | base64 --decode > orinoco-internal-ca.crt
```

Import `orinoco-internal-ca.crt` as a trusted CA in the store used by your
browser. This is the original Woodpecker CA, so an existing import also
trusts the new hostnames. Cert-manager issues and renews a separate server
certificate for each hostname. Back up the `cert-manager/woodpecker-ca` Secret
securely if you want to preserve trust through a cluster rebuild. The Secret
contains the CA signing key. [cert-manager CA issuer](https://cert-manager.io/docs/configuration/ca/)

## Sign in to Argo Workflows

On Orinoco, open [Argo Workflows](https://argo.cluster.badgerfields.internal)
and sign in through authentik. See the [Workflow roles](sso.md#sign-in-to-the-other-apps).

For token-based access, generate a one-hour token in the `argo` namespace.

```sh
kubectl --context orinoco -n argo create token argo-workflows-server --duration=1h
```

Open [Argo Workflows](https://argo.cluster.badgerfields.internal) and paste
`Bearer ` followed by the token into the login field. Keep the token private.

## Sign in to Argo CD

Open [Argo CD](https://argocd.cluster.badgerfields.internal) and sign in with
authentik once your account has access. See [Orinoco single sign-on](sso.md#sign-in-to-argo-cd).
For recovery, use the local `admin` credentials from
[Argo CD bootstrap](01-bootstrap.md#bootstrap-and-access).

## Sign in to Headlamp

Open [Headlamp](https://headlamp.cluster.badgerfields.internal) and choose
**Sign in**. Your authentik account needs the `headlamp-viewers` group.
For details, see the [SSO guide](sso.md#sign-in-to-the-other-apps).

For token-based recovery, use the following steps.

Once your browser trusts the [Orinoco CA](#trust-orinocos-https-services),
generate a one-hour token for the read-only `headlamp-viewer` service account:

```sh
kubectl --context orinoco -n headlamp create token headlamp-viewer --duration=1h
```

Open [Headlamp](https://headlamp.cluster.badgerfields.internal) and paste the
token into the login field. Keep the token private and rerun the command when
it expires.
