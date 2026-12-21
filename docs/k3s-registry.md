# K3s setup

This setup installs the same Argo CD, Argo Workflows, Distribution registry,
registry UI and build Workflow used on Minikube. It targets a single K3s node.
The registry stores images on a 20 Gi `local-path` persistent volume and uses
plain HTTP at `localhost:5000` **on the K3s node**; it does not need DNS.

First, configure K3s on the node to pull images from that HTTP address. Copy
[`config/k3s/registries.yaml`](../config/k3s/registries.yaml) to
`/etc/rancher/k3s/registries.yaml` and restart K3s:

```sh
sudo install -D -m 0644 config/k3s/registries.yaml /etc/rancher/k3s/registries.yaml
sudo systemctl restart k3s
```

Run those commands on the K3s node from a checkout of this repository. If NixOS
manages `/etc/rancher/k3s`, put the same YAML in your NixOS configuration and
apply that configuration instead. Keep TCP port 5000 closed in the node's
firewall: the registry has no authentication or TLS.

Push this repository before setup so Argo CD can read it. From a machine with
the [K3s kubecontext](cluster-access.md), run:

```sh
scripts/setup-k3s.sh k3s-server
kubectl --context k3s-server -n argocd get applications
kubectl --context k3s-server -n registry get pvc,pods,svc
```

The script installs Argo CD and applies `k3s-root`. The root Application owns
Workflows, the registry, UI and CI. It is safe to run the script again. The
reading-list app remains inactive until its first image is built. Follow
[build and promote](03-build-pipeline.md) to enable it.

On the K3s node, check the registry:

```sh
curl -fsS http://localhost:5000/v2/
curl -fsS http://localhost:5000/v2/_catalog
```

An empty catalog is expected until an image has been pushed. To open the UI
from your workstation, run:

```sh
kubectl --context k3s-server -n registry-ui port-forward svc/registry-ui 8081:80
```

Open <http://localhost:8081>. Image names shown with `localhost:5000` are
usable on the K3s node. That address does not point to the registry from your
workstation. The UI hides delete controls; the registry itself is still
unauthenticated.

The K3s build Workflow pushes to `localhost:5000` using host networking and
BuildKit's HTTP registry setting. The K3s node can pull images such as
`localhost:5000/read-later:latest`.

The volume survives registry pod restarts, but `local-path` storage belongs to
this node. Back up the volume if you need to preserve images. Before adding
another node, give the registry a shared address and configure that address in
K3s and the build Workflow on every node.
