# Deployment and recovery

The reading-list app stores links in `/data/links.json` on the `read-later-data`
PVC. Keep one replica and back up the volume if its data matters.

A release is selected by the image digest in `clusters/minikube/example/deployment.yaml`.
Revert that Git change to roll back while the earlier digest is still in the
Minikube registry. Replacing the registry pod or deleting Minikube loses its
images. Rebuild the app from a pushed commit and promote the new digest. If you
recreated the cluster, run `scripts/setup.sh` first. Restore the app PVC before
enabling its Application if you need the previous links.
