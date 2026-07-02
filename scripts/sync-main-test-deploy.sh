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
master_branch="${MASTER_BRANCH:-master}"
primary_branch="${PRIMARY_BRANCH:-main}"
upstream_branch="${UPSTREAM_BRANCH:-$master_branch}"
run_tests="${RUN_DEPLOY_TESTS:-1}"

require_clean_worktree() {
    if [[ -n "$(git status --porcelain)" ]]; then
        echo "Refusing to continue: working tree has uncommitted or untracked changes." >&2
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

sync_master_branch() {
    git fetch --prune "$origin_remote"
    if git remote get-url "$upstream_remote" >/dev/null 2>&1; then
        git fetch --prune "$upstream_remote"
    fi

    if ! git show-ref --verify --quiet "refs/heads/$master_branch"; then
        if remote_has_branch "$origin_remote" "$master_branch"; then
            git fetch "$origin_remote" "$master_branch:$master_branch"
        else
            echo "Missing local and remote '$master_branch' branch." >&2
            exit 1
        fi
    fi

    git switch "$master_branch"

    if remote_has_branch "$origin_remote" "$master_branch"; then
        git pull --ff-only "$origin_remote" "$master_branch"
    fi

    if git remote get-url "$upstream_remote" >/dev/null 2>&1 && remote_has_branch "$upstream_remote" "$upstream_branch"; then
        git merge --ff-only "$upstream_remote/$upstream_branch"
        git push "$origin_remote" "$master_branch"
    fi
}

merge_master_into_main() {
    "$script_dir/bootstrap-main-branch.sh"
    git switch "$primary_branch"

    if remote_has_branch "$origin_remote" "$primary_branch"; then
        git pull --ff-only "$origin_remote" "$primary_branch"
    fi

    if ! git merge --no-edit "$master_branch"; then
        git merge --abort >/dev/null 2>&1 || true
        echo "Merge from '$master_branch' into '$primary_branch' failed. Resolve conflicts manually." >&2
        exit 1
    fi
}

require_clean_worktree
require_remote "$origin_remote"

sync_master_branch
merge_master_into_main

if [[ "$run_tests" == "1" ]]; then
    "$script_dir/run-deployment-tests.sh"
fi

git push "$origin_remote" "$primary_branch"

"$script_dir/build-and-push-image.sh"
"$script_dir/deploy-microk8s.sh"

echo "Synced '$master_branch', merged into '$primary_branch', tested, and deployed."
