#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mkdir -p logs
log_file="logs/download-bf16-$(date +%Y%m%d-%H%M%S).log"
printf '下载日志：%s/%s\n' "$PWD" "$log_file"

download() {
    export PIP_INDEX_URL="https://repo.huaweicloud.com/repository/pypi/simple/"
    export PIP_CACHE_DIR="$PWD/.cache/pip"
    export MODELSCOPE_CACHE="$PWD/.cache/modelscope"
    if [[ ! -x .venv-download/bin/python ]]; then
        local base_python
        base_python="$(command -v python3 || printf '%s' /root/miniconda3/bin/python3)"
        "$base_python" -m venv .venv-download || return
    fi
    .venv-download/bin/python -c 'import modelscope' >/dev/null 2>&1 ||
        .venv-download/bin/python -m pip install modelscope || return
    .venv-download/bin/python -u download_model.py
}

download 2>&1 | tee -a "$log_file"
