# Minikube registry

`scripts/setup.sh` runs Distribution in Minikube with a 10 Gi PVC. The build
Workflow uses host networking to push to `localhost:5000/read-later`; the node
pulls from the same address. The registry is plain HTTP without authentication,
for this local Minikube example.

Start Minikube with `--insecure-registry=localhost:5000` so its container runtime
can pull from the HTTP registry. For an existing cluster, stop it and start it
again with that flag before running setup.

Check that it is ready:

```sh
kubectl --context minikube -n registry get pvc,pods,svc
minikube ssh -- curl -fsS http://localhost:5000/v2/
minikube ssh -- curl -fsS http://localhost:5000/v2/_catalog
```

Argo CD also installs a UI for browsing repositories, tags and digests. After
`minikube-registry-ui` is healthy, forward its service:

```sh
kubectl --context minikube -n registry-ui port-forward svc/registry-ui 8081:80
```

Open <http://localhost:8081>. The UI hides its delete controls, but the local
registry itself remains unauthenticated.

The PVC keeps images when the registry pod is replaced. Deleting the Minikube
cluster also deletes its local storage. If the catalog is empty, rebuild the app.

If you previously used Minikube's registry addon, setup disables it to free node
port 5000. Its images are not copied into the new PVC. Rebuild the app and update
the digest in the Deployment before recreating its pod.
