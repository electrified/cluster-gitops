#!/usr/bin/env bash
set -euo pipefail

context="${1:-k3s-server}"
exec "$(dirname "$0")/bootstrap.sh" k3s "$context"
