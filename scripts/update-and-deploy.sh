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

image_tag="${IMAGE_TAG:-}"

if [[ -n "$image_tag" ]]; then
    IMAGE_TAG="$image_tag" "$script_dir/sync-main-test-deploy.sh"
else
    "$script_dir/sync-main-test-deploy.sh"
fi
