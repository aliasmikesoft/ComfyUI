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

python_bin="${PYTHON_BIN:-python}"
run_unit_tests="${RUN_UNIT_TESTS:-1}"
run_launch_test="${RUN_LAUNCH_TEST:-1}"
launch_host="${LAUNCH_TEST_HOST:-127.0.0.1}"
launch_port="${LAUNCH_TEST_PORT:-8188}"
launch_timeout="${LAUNCH_TEST_TIMEOUT:-30}"
launch_log="${LAUNCH_TEST_LOG:-$script_dir/.launch-test.log}"
filtered_launch_log="${LAUNCH_TEST_FILTERED_LOG:-$script_dir/.launch-test.filtered.log}"
keep_launch_test_logs="${KEEP_LAUNCH_TEST_LOGS:-0}"

require_command() {
    local command_name="$1"
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "Missing required command: $command_name" >&2
        exit 1
    fi
}

run_unit_test_suite() {
    echo "Running unit tests..."
    "$python_bin" -m pytest tests-unit
}

run_launch_smoke_test() {
    local server_pid=""
    local waited=0

    require_command curl

    rm -f "$launch_log" "$filtered_launch_log"

    cleanup() {
        if [[ -n "$server_pid" ]] && kill -0 "$server_pid" >/dev/null 2>&1; then
            kill "$server_pid"
            wait "$server_pid" 2>/dev/null || true
        fi

        if [[ "$keep_launch_test_logs" != "1" ]]; then
            rm -f "$launch_log" "$filtered_launch_log"
        fi
    }

    trap cleanup EXIT

    echo "Running launch smoke test..."
    "$python_bin" main.py --cpu --listen "$launch_host" --port "$launch_port" --disable-auto-launch >"$launch_log" 2>&1 &
    server_pid="$!"

    while (( waited < launch_timeout )); do
        if ! kill -0 "$server_pid" >/dev/null 2>&1; then
            echo "ComfyUI exited before becoming ready." >&2
            cat "$launch_log" >&2
            exit 1
        fi

        if curl --silent --fail "http://${launch_host}:${launch_port}/queue" >/dev/null; then
            break
        fi

        sleep 1
        ((waited += 1))
    done

    if (( waited >= launch_timeout )); then
        echo "Timed out waiting for ComfyUI to start on ${launch_host}:${launch_port}." >&2
        cat "$launch_log" >&2
        exit 1
    fi

    grep -Fv "Found comfy_kitchen backend triton: {'available': False, 'disabled': True, 'unavailable_reason': \"ImportError: No module named 'triton'\", 'capabilities': []}" "$launch_log" \
        | grep -Fv "Found comfy_kitchen backend triton: {'available': False, 'disabled': False, 'unavailable_reason': \"ImportError: No module named 'triton'\", 'capabilities': []}" \
        >"$filtered_launch_log" || true

    if grep -qE "Exception|Error" "$filtered_launch_log"; then
        echo "Unhandled exception/error found in ComfyUI launch log." >&2
        cat "$filtered_launch_log" >&2
        exit 1
    fi
}

if [[ "$run_unit_tests" == "1" ]]; then
    run_unit_test_suite
fi

if [[ "$run_launch_test" == "1" ]]; then
    run_launch_smoke_test
fi

echo "Deployment tests completed."
