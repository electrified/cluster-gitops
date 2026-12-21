# Minikube registry

`scripts/setup.sh` enables Minikube's `registry` addon. The builder runs with
host networking and pushes to `localhost:5000/read-later`; Minikube nodes pull
from the same address. The registry is plain HTTP and has no authentication, so
use it only for this local Minikube example. There are no certificates, passwords
or Docker pull secrets to create.

Check that it is ready:

```sh
minikube addons list
kubectl --context minikube -n kube-system get pods -l kubernetes.io/minikube-addons=registry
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

The registry addon does not persist image data outside its pod. Replacing that pod
or deleting the cluster loses the images. If the catalog is empty, rebuild the app;
the UI cannot restore images that are no longer in the registry. For a longer-lived
cluster, use a registry with durable storage, TLS and authentication, and change the
builder and Deployment image references to its address.
