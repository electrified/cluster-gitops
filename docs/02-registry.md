# 2. Install the cluster image registry

Use CNCF Distribution in namespace `registry`. A single replica with persistent filesystem storage is sufficient for the initial home cluster. It supports OCI images, TLS and bcrypt HTTP basic authentication. It has no per-repository read/write authorization with basic authentication, so treat all registry credentials as capable of pushing images. If separate pull-only and push permissions become necessary, use a token authorization service or switch to Harbor with project-scoped robot accounts. See [Distribution deployment guide](https://distribution.github.io/distribution/about/deploying/).

## Enable the static manifests

Edit `clusters/minikube/registry/`: choose the registry image, NodePort, existing
StorageClass and capacity. The supplied PVC uses `standard` and 5 GiB for Minikube.
Set up a stable DNS endpoint and node trust, then restore `registry-tls` (keys
`tls.crt`, `tls.key`) and `registry-htpasswd` (key `htpasswd`) using the
[bootstrap secret instructions](01-bootstrap.md):

```sh
kubectl --context minikube apply -f bootstrap/minikube/namespaces.yaml
set -o pipefail
sops --decrypt clusters/minikube/secrets/registry-tls.enc.yaml | kubectl --context minikube apply -f -
sops --decrypt clusters/minikube/secrets/registry-htpasswd.enc.yaml | kubectl --context minikube apply -f -
```

Check both Secrets exist before moving `clusters/minikube/optional-apps/registry.yaml`
to `clusters/minikube/apps/registry.yaml` and committing/pushing the change.
Check the resulting PV reclaim policy; PVC annotations do not replace backups.
The static local-volume example below is an alternative to `registry/storage.yaml`;
replace that file rather than creating a second PVC definition.

## Network and TLS

Choose a stable DNS name reachable from both Kubernetes nodes and CI pods. The example uses `registry.home.arpa:30443`, with a DNS record pointing at a reachable LAN IP of the cluster. A TLS-enabled registry on a Kubernetes NodePort exposes the same address to the image builder and containerd. Check the DNS resolver used by CoreDNS as well as those used by the hosts. Kubernetes Service DNS names such as `registry.registry.svc.cluster.local` are unsuitable as a shared endpoint unless node DNS is configured for them.

Issue a certificate for the chosen hostname from a trusted CA. An internal CA works with local DNS. Keep the CA signing key outside the cluster. Put the TLS key and certificate chain in the `registry-tls` Secret and the CA certificate in the NixOS configuration and the trust store of any CI builder. Generate bcrypt htpasswd credentials interactively with `htpasswd -nB build-user` and store the resulting file in the `registry-htpasswd` Secret under key `htpasswd`. Supply matching Docker config credentials to the image builder and kubelet using the secrets described in step 1. Use password prompts or file/stdin-based inputs to avoid putting secrets into terminal history.

For a private CA, configure trust in the container runtime on every pulling node. The following is a K3s/NixOS example; use your distribution's equivalent on other installations. The public CA certificate can be tracked in the NixOS repository. The equivalent NixOS configuration is:

```nix
security.pki.certificateFiles = [ ./registry-ca.pem ];
environment.etc."rancher/k3s/registries.yaml".text = ''
  configs:
    "registry.home.arpa:30443":
      tls:
        ca_file: /etc/ssl/certs/registry-ca.pem
'';
environment.etc."ssl/certs/registry-ca.pem".source = ./registry-ca.pem;
```

Merge the `configs` entry into any existing registry configuration. On NixOS versions exposing a dedicated K3s registry option, use that option if it already manages the same file. Restart/rebuild the affected K3s nodes so containerd reloads its configuration. Verify the mounted CA path, DNS and certificate SAN. Authentication for application pulls will come from the namespace's `registry-pull` Secret. Preserve TLS verification in the image builder and K3s. See [K3s private registry configuration](https://docs.k3s.io/installation/private-registry).

## Alternative: static local storage

Allocate an appropriately sized filesystem, initially 50 GiB as a planning estimate, under a persistent disk mount (for example `/srv/registry`). Define the mount and directory in NixOS, with permissions for the registry container's runtime UID. For a single-node installation, commit a static `local` PersistentVolume with `persistentVolumeReclaimPolicy: Retain`, actual node hostname affinity, `ReadWriteOnce`, and a dedicated StorageClass with `kubernetes.io/no-provisioner` and `WaitForFirstConsumer`. Create a matching PVC named `registry-data` in namespace `registry`. Ensure the volume binds to the intended PV. A shared storage backend is required before scaling to multiple replicas.

Annotate the PV and PVC with `argocd.argoproj.io/sync-options: Prune=false,Delete=false` to protect the registry data when changing Applications. Keep backups outside the cluster even with Retain configured. Record restore and filesystem ownership procedures.

Example `clusters/minikube/registry/storage.yaml` (replace `<NODE_HOSTNAME>` with the actual label and confirm the directory exists on that node):

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: registry-local
provisioner: kubernetes.io/no-provisioner
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Retain
---
apiVersion: v1
kind: PersistentVolume
metadata:
  name: registry-data
  annotations:
    argocd.argoproj.io/sync-options: Prune=false,Delete=false
spec:
  capacity:
    storage: 50Gi
  accessModes: [ReadWriteOnce]
  persistentVolumeReclaimPolicy: Retain
  storageClassName: registry-local
  local:
    path: /srv/registry
  nodeAffinity:
    required:
      nodeSelectorTerms:
        - matchExpressions:
            - key: kubernetes.io/hostname
              operator: In
              values: [<NODE_HOSTNAME>]
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: registry-data
  namespace: registry
  annotations:
    argocd.argoproj.io/sync-options: Prune=false,Delete=false
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: registry-local
  resources:
    requests:
      storage: 50Gi
```

## Registry manifests

The Deployment and Service are checked in under `clusters/minikube/registry/`. The following YAML illustrates their structure for a manual installation; do not add duplicate definitions alongside the checked-in YAML. Replace `<PINNED_REGISTRY_IMAGE>` with the approved official Distribution `registry` v3 image (prefer an image digest from the release). Pin the deployment to the storage node via the local PV's node affinity. The registry runs over HTTPS directly, so it does not require a public ingress.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: registry
  namespace: registry
spec:
  replicas: 1
  strategy:
    type: Recreate
  selector:
    matchLabels:
      app: registry
  template:
    metadata:
      labels:
        app: registry
    spec:
      containers:
        - name: registry
          image: <PINNED_REGISTRY_IMAGE>
          ports:
            - containerPort: 5000
              name: registry
          env:
            - name: REGISTRY_HTTP_ADDR
              value: :5000
            - name: REGISTRY_HTTP_TLS_CERTIFICATE
              value: /tls/tls.crt
            - name: REGISTRY_HTTP_TLS_KEY
              value: /tls/tls.key
            - name: REGISTRY_AUTH
              value: htpasswd
            - name: REGISTRY_AUTH_HTPASSWD_REALM
              value: the cluster registry
            - name: REGISTRY_AUTH_HTPASSWD_PATH
              value: /auth/htpasswd
            - name: REGISTRY_STORAGE_FILESYSTEM_ROOTDIRECTORY
              value: /var/lib/registry
          readinessProbe:
            tcpSocket:
              port: registry
          volumeMounts:
            - name: data
              mountPath: /var/lib/registry
            - name: tls
              mountPath: /tls
              readOnly: true
            - name: auth
              mountPath: /auth
              readOnly: true
      volumes:
        - name: data
          persistentVolumeClaim:
            claimName: registry-data
        - name: tls
          secret:
            secretName: registry-tls
        - name: auth
          secret:
            secretName: registry-htpasswd
---
apiVersion: v1
kind: Service
metadata:
  name: registry
  namespace: registry
spec:
  type: NodePort
  selector:
    app: registry
  ports:
    - port: 5000
      targetPort: registry
      nodePort: 30443
```

See [Distribution configuration](https://distribution.github.io/distribution/about/configuration/) for storage and registry options. Use a stable `REGISTRY_HTTP_SECRET` from an encrypted Secret if the registry is later replicated. Add pod resource limits based on the available host capacity.

The optional Application is in `clusters/minikube/optional-apps/registry.yaml`. Its structure is:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: minikube-registry
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/electrified/cluster-gitops.git
    targetRevision: main
    path: clusters/minikube/registry
  destination:
    server: https://kubernetes.default.svc
    namespace: registry
  syncPolicy:
    automated:
      selfHeal: true
      prune: false
    syncOptions:
      - CreateNamespace=true
```

## Verify the registry before building

```sh
kubectl --context minikube -n registry rollout status deployment/registry --timeout=5m
kubectl --context minikube -n registry get pvc,svc,pods
curl --cacert registry-ca.pem -I https://registry.home.arpa:30443/v2/
curl --cacert registry-ca.pem -u build-user https://registry.home.arpa:30443/v2/
```

The anonymous request should return 401 and the authenticated request 200. Repeat from a node and from a diagnostic pod with the CA mounted. Push a disposable test image using a trusted OCI client (for example `skopeo copy` or `docker push`) and verify a fresh Kubernetes pod pulls it using `registry-pull` in the pod's namespace. Test on each node that will host the example application. Ensure the image digest matches after a registry pod restart.

Keep the registry independent of images stored only inside itself. Its own image, controller images and CI builder image must be available from an external registry or preloaded recovery archive. Back up the registry volume off-cluster and retain all digests referenced by Git deployment history that you expect to roll back to. Registry garbage collection should follow a separately tested retention procedure.
