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
