#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
env_file="${DEPLOY_ENV_FILE:-$script_dir/comfyui-deploy.env}"
if [[ -f "$env_file" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "$env_file"
    set +a
fi

image_repo="${IMAGE_REPO:-registry.k8s.mikesoft.io/comfyui}"
image_tag="${IMAGE_TAG:-$(git rev-parse --short=12 HEAD)}"
namespace="${K8S_NAMESPACE:-comfyui}"
deployment="${K8S_DEPLOYMENT:-comfyui}"
container_name="${K8S_CONTAINER:-comfyui}"
manifest_path="${K8S_MANIFEST:-}"
rollout_timeout="${ROLLOUT_TIMEOUT:-10m}"

if ! command -v microk8s >/dev/null 2>&1; then
    echo "microk8s is not installed or not on PATH." >&2
    exit 1
fi

if [[ -n "$manifest_path" ]]; then
    microk8s kubectl apply -f "$manifest_path"
fi

microk8s kubectl -n "$namespace" set image "deployment/$deployment" "$container_name=$image_repo:$image_tag"
microk8s kubectl -n "$namespace" rollout status "deployment/$deployment" --timeout="$rollout_timeout"
microk8s kubectl -n "$namespace" get deployment "$deployment"

echo "Deployed '$image_repo:$image_tag' to '$namespace/$deployment'."
