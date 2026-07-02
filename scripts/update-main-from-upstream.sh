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
upstream_remote="${UPSTREAM_REMOTE:-upstream}"
primary_branch="${PRIMARY_BRANCH:-main}"
upstream_branch="${UPSTREAM_BRANCH:-}"

require_clean_worktree() {
    if ! git diff --quiet || ! git diff --cached --quiet; then
        echo "Refusing to continue: working tree has uncommitted changes." >&2
        exit 1
    fi
}

require_remote() {
    local remote_name="$1"
    if ! git remote get-url "$remote_name" >/dev/null 2>&1; then
        echo "Missing git remote: $remote_name" >&2
        if [[ "$remote_name" == "$upstream_remote" ]]; then
            echo "Add it with: git remote add $upstream_remote https://github.com/comfyanonymous/ComfyUI.git" >&2
        fi
        exit 1
    fi
}

remote_has_branch() {
    local remote_name="$1"
    local branch_name="$2"
    git ls-remote --exit-code --heads "$remote_name" "$branch_name" >/dev/null 2>&1
}

detect_upstream_branch() {
    if [[ -n "$upstream_branch" ]]; then
        echo "$upstream_branch"
        return
    fi

    if remote_has_branch "$upstream_remote" main; then
        echo "main"
        return
    fi

    if remote_has_branch "$upstream_remote" master; then
        echo "master"
        return
    fi

    echo "Could not detect upstream branch on remote '$upstream_remote'." >&2
    exit 1
}

require_clean_worktree
require_remote "$origin_remote"
require_remote "$upstream_remote"

"$script_dir/bootstrap-main-branch.sh"

resolved_upstream_branch="$(detect_upstream_branch)"

git fetch --prune "$origin_remote"
git fetch --prune "$upstream_remote"

git switch "$primary_branch"

if remote_has_branch "$origin_remote" "$primary_branch"; then
    git pull --ff-only "$origin_remote" "$primary_branch"
fi

git merge --ff-only "$upstream_remote/$resolved_upstream_branch"
git push "$origin_remote" "$primary_branch"

echo "Updated '$primary_branch' from '$upstream_remote/$resolved_upstream_branch' and pushed to '$origin_remote'."
