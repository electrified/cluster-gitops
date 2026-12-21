# Build and promote the reading-list app

The source and Dockerfile live in [gitops-example-app](https://github.com/electrified/gitops-example-app).
Push the app commit to GitHub before building it. `scripts/setup.sh` enables the
Minikube registry, installs Argo Workflows, and creates the `minikube-ci` Argo CD
Application. Wait for that Application to sync:

```sh
kubectl --context minikube -n argocd get applications
kubectl --context minikube -n argo get workflowtemplate/read-later-build
```

From the app checkout, build a commit:

```sh
revision=$(git rev-parse HEAD)
argo submit -n argo --from workflowtemplate/read-later-build \
  -p revision="$revision" --watch
```

The Workflow checks out the commit, runs the Go tests during the Docker build,
and pushes both `localhost:5000/read-later:<commit SHA>` and
`localhost:5000/read-later:latest` to Minikube's registry. Each build moves
`latest` to its image. The Workflow prints the image reference with its digest,
such as `localhost:5000/read-later@sha256:...`.
The builder uses host networking so it can reach the registry at `localhost:5000`.

Set `image` in `clusters/minikube/example/deployment.yaml` to that digest so the
deployed version stays fixed when `latest` changes. Move
`clusters/minikube/optional-apps/example.yaml` to `clusters/minikube/apps/example.yaml`,
commit and push. Argo CD deploys the image:

```sh
kubectl --context minikube -n example rollout status deployment/read-later --timeout=5m
kubectl --context minikube -n example port-forward svc/read-later 8080:80
```

Open <http://localhost:8080>. The app stores its links on a 1 GiB PVC. Keep one
replica and back up the volume if its data matters. Later releases only change
the image digest in Git. Reverting that edit rolls back while the earlier image
remains in the registry.

The Workflow reads the app repository without credentials. For a private source,
add a Git credential to its artifact as shown in the [Argo Git artifact example](https://github.com/argoproj/argo-workflows/blob/main/examples/input-artifact-git.yaml).
