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
fallback_branch="${FALLBACK_SOURCE_BRANCH:-master}"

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
        exit 1
    fi
}

remote_has_branch() {
    local remote_name="$1"
    local branch_name="$2"
    git ls-remote --exit-code --heads "$remote_name" "$branch_name" >/dev/null 2>&1
}

require_clean_worktree
require_remote "$origin_remote"

if git show-ref --verify --quiet "refs/heads/$primary_branch"; then
    echo "Local branch '$primary_branch' already exists."
else
    if remote_has_branch "$origin_remote" "$primary_branch"; then
        git fetch "$origin_remote" "$primary_branch"
        git switch -c "$primary_branch" --track "$origin_remote/$primary_branch"
    else
        if ! git show-ref --verify --quiet "refs/heads/$fallback_branch"; then
            echo "Neither '$primary_branch' nor fallback '$fallback_branch' exists locally." >&2
            exit 1
        fi

        git switch -c "$primary_branch" "$fallback_branch"
        git push -u "$origin_remote" "$primary_branch"
    fi
fi

current_upstream="$(git for-each-ref --format='%(upstream:short)' "refs/heads/$primary_branch")"
if [[ -z "$current_upstream" ]] && remote_has_branch "$origin_remote" "$primary_branch"; then
    git branch --set-upstream-to="$origin_remote/$primary_branch" "$primary_branch"
fi

echo "Branch '$primary_branch' is ready."
