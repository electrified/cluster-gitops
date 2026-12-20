# Deployment and recovery

The reading-list app stores links in `/data/links.json` on the `read-later-data` PVC. Keep one replica. The PVC is marked to avoid Argo CD pruning and deletion, but its storage backend still needs an external backup if the links matter.

A release is selected by the image digest in `clusters/minikube/example/deployment.yaml`. Argo CD deploys Git changes. Revert that commit to roll back, and keep the earlier image digest in the registry. If an image is missing, restore it from an OCI archive or rebuild and explicitly promote its new digest.

For a clean rebuild, restore the Kubernetes cluster and registry trust, install Argo CD with `scripts/setup.sh`, restore registry data and Secrets, enable the registry and CI Applications, then build or restore the image. Restore the app PVC before enabling the example Application. Test the page and its data through `kubectl --context minikube -n example port-forward svc/read-later 8080:80`.

Keep the Git repos, registry blobs, SOPS age key, TLS material, storage backup and any required controller images outside the cluster. The example app's Git source alone cannot reproduce its stored links or an exact previous image digest.
