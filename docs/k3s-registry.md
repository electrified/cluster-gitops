# K3s registry

This setup runs a registry and its web UI on a single K3s node. Images are stored
on a 20 Gi `local-path` persistent volume. The registry uses plain HTTP at
`localhost:5000` **on the K3s node**; it does not need DNS.

First, configure K3s on the node to pull images from that HTTP address. Copy
[`bootstrap/k3s/registries.yaml`](../bootstrap/k3s/registries.yaml) to
`/etc/rancher/k3s/registries.yaml` and restart K3s:

```sh
sudo install -D -m 0644 bootstrap/k3s/registries.yaml /etc/rancher/k3s/registries.yaml
sudo systemctl restart k3s
```

Run those commands on the K3s node from a checkout of this repository. If NixOS
manages `/etc/rancher/k3s`, put the same YAML in your NixOS configuration and
apply that configuration instead. Keep TCP port 5000 closed in the node's
firewall: the registry has no authentication or TLS.

From a machine with the [K3s kubecontext](cluster-access.md), install the
registry and UI:

```sh
scripts/setup-k3s-registry.sh k3s-server
kubectl --context k3s-server -n registry get pvc,pods,svc
```

On the K3s node, check the registry:

```sh
curl -fsS http://localhost:5000/v2/
curl -fsS http://localhost:5000/v2/_catalog
```

An empty catalog is expected until an image has been pushed. To open the UI
from your workstation, run:

```sh
kubectl --context k3s-server -n registry port-forward svc/registry-ui 8081:80
```

Open <http://localhost:8081>. Image names shown with `localhost:5000` are
usable on the K3s node. That address does not point to the registry from your
workstation. The UI hides delete controls; the registry itself is still
unauthenticated.

The existing Minikube build Workflow pushes to `localhost:5000` using host
networking. A K3s build Workflow can use the same address and BuildKit HTTP
setting, but the Minikube CI Application does not install that Workflow on K3s.
The K3s node can then pull images such as `localhost:5000/read-later:latest`.

The volume survives registry pod restarts, but `local-path` storage belongs to
this node. Back up the volume if you need to preserve images. Before adding
another node, give the registry a shared address and configure that address in
K3s and the build Workflow on every node.
