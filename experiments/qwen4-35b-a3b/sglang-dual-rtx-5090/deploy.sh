#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$project_dir"
umask 077
mkdir -p logs
log_file="$(mktemp "logs/sglang-$(date +%Y%m%d-%H%M%S)-XXXXXX")"
printf '服务日志：%s/%s\n' "$project_dir" "$log_file"
run_server() {
    : "${QWEN_API_KEY:?请先设置并导出 QWEN_API_KEY}"
    local max_requests="${QWEN_MAX_RUNNING_REQUESTS:-1}"
    if [[ ! "$max_requests" =~ ^[1-9][0-9]*$ ]]; then
        echo 'QWEN_MAX_RUNNING_REQUESTS 必须是正整数' >&2
        return 1
    fi
    local model_dir="$project_dir/models/Qwen4-35B-A3B-NVFP4"
    local python_bin="$project_dir/.venv/bin/python"
    if [[ ! -x "$python_bin" ]]; then
        echo '请先执行 ./init_env.sh' >&2
        return 1
    fi
    if [[ ! -s "$model_dir/model.safetensors.index.json" ]]; then
        echo '请先执行 .venv/bin/python download_model.py 并等待下载完成' >&2
        return 1
    fi

    export PYTHONUNBUFFERED=1
    export CUDA_HOME="$project_dir/.cache/cuda-compiler/nvidia/cu13"
    export PATH="$project_dir/.venv/bin:$CUDA_HOME/bin:$PATH"
    export HF_ENDPOINT="https://hf-mirror.com"
    export HF_HOME="$project_dir/.cache/huggingface"
    export XDG_CACHE_HOME="$project_dir/.cache"
    export TMPDIR="$project_dir/.cache/tmp"
    mkdir -p "$TMPDIR"
    exec "$python_bin" -u -m sglang.launch_server \
        --model-path "$model_dir" \
        --served-model-name qwen4-35b-a3b \
        --trust-remote-code \
        --tp 2 \
        --context-length 262144 \
        --max-total-tokens 262144 \
        --max-running-requests "$max_requests" \
        --ple-offload-embedding \
        --qsa-indexer-dtype fp8_e4m3 \
        --reasoning-parser qwen4 \
        --tool-call-parser qwen4 \
        --host 0.0.0.0 \
        --port 6006 \
        --api-key "$QWEN_API_KEY" \
        "$@"
}

run_server "$@" 2>&1 | tee -a "$log_file"
