#!/usr/bin/env bash
set -euo pipefail

context="${1:-minikube}"
minikube -p "$context" addons disable registry
exec "$(dirname "$0")/bootstrap.sh" minikube "$context"
