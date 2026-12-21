# Deployment and recovery

The reading-list app stores links in `/data/links.json` on the `read-later-data`
PVC. Keep one replica and back up the volume if its data matters.

A release is selected by the image digest in `clusters/minikube/example/deployment.yaml`.
Revert that Git change to roll back while the earlier digest is still in the
Minikube registry. The registry PVC keeps images when its pod is replaced;
deleting the Minikube cluster loses them. Rebuild the app from a pushed commit
and promote the new digest if the registry data is lost. If you recreated the
cluster, run `scripts/setup.sh` first. Restore the app PVC before
enabling its Application if you need the previous links.
