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

origin_remote="${ORIGIN_REMOTE:-origin}"
primary_branch="${PRIMARY_BRANCH:-main}"
image_repo="${IMAGE_REPO:-registry.k8s.mikesoft.io/comfyui}"
image_tag="${IMAGE_TAG:-$(git rev-parse --short=12 HEAD)}"
push_latest="${PUSH_LATEST_TAG:-1}"

require_clean_worktree() {
    if ! git diff --quiet || ! git diff --cached --quiet; then
        echo "Refusing to continue: working tree has uncommitted changes." >&2
        exit 1
    fi
}

current_branch="$(git branch --show-current)"
if [[ "$current_branch" != "$primary_branch" ]]; then
    echo "Refusing to build from '$current_branch'. Switch to '$primary_branch' first." >&2
    exit 1
fi

require_clean_worktree
git fetch "$origin_remote" "$primary_branch" >/dev/null 2>&1 || true

if git rev-parse --verify "$origin_remote/$primary_branch" >/dev/null 2>&1; then
    local_head="$(git rev-parse HEAD)"
    remote_head="$(git rev-parse "$origin_remote/$primary_branch")"
    if [[ "$local_head" != "$remote_head" ]]; then
        echo "Local '$primary_branch' is not aligned with '$origin_remote/$primary_branch'." >&2
        exit 1
    fi
fi

docker build -t "$image_repo:$image_tag" -t "$image_repo:latest" .
docker push "$image_repo:$image_tag"

if [[ "$push_latest" == "1" ]]; then
    docker push "$image_repo:latest"
fi

echo "Built and pushed '$image_repo:$image_tag'."
