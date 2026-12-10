#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$project_dir"
export HF_HOME="$project_dir/.cache/huggingface"
export TMPDIR="$project_dir/.cache/tmp"
export PIP_INDEX_URL="https://repo.huaweicloud.com/repository/pypi/simple/"
export HF_ENDPOINT="https://hf-mirror.com"
export UV_CACHE_DIR="$project_dir/.cache/uv"
export UV_DEFAULT_INDEX="$PIP_INDEX_URL"
export UV_CONCURRENT_DOWNLOADS=4
export UV_CONCURRENT_BUILDS=1
export UV_SYSTEM_CERTS=true
export PIP_CACHE_DIR="$project_dir/.cache/pip"
export XDG_CACHE_HOME="$project_dir/.cache"
umask 077
mkdir -p "$TMPDIR" logs
log_file="$(mktemp "logs/init-bf16-$(date +%Y%m%d-%H%M%S)-XXXXXX.log")"
printf '环境日志：%s/%s\n' "$project_dir" "$log_file"

(
    # Qwen4 cookbook installation, pinned to the documented support branch.
    sglang_revision=1aa4540dc6805eb907f904d16592c15707f98b76
    archive="$project_dir/vendor/sglang-1aa4540.tar.gz"
    source_dir="$project_dir/.cache/sglang-source"
    if [[ ! -f "$archive" ]]; then
        echo "缺少 SGLang 源码包，请先按本目录 README 的说明下载。" >&2
        exit 1
    fi
    printf '%s  %s\n' '206192a09a7bdf5fb6ded5bacccc46cf0b5080696412a19a1225c9913d447fca' "$archive" | sha256sum -c -
    mkdir -p "$source_dir"
    tar -xzf "$archive" -C "$source_dir"

    # AutoDL non-interactive SSH sessions may omit the base Conda interpreter.
    python_bin="$project_dir/.venv/bin/python"
    if [[ ! -x "$python_bin" ]]; then
        base_python="$(command -v python3 || printf '%s' /root/miniconda3/bin/python3)"
        "$base_python" -m venv "$project_dir/.venv"
    fi
    export PATH="$project_dir/.venv/bin:$PATH"
    "$python_bin" -m pip install uv
    uv pip install --python "$python_bin" \
        setuptools setuptools-rust setuptools-scm wheel

    # The Python HTTP server supports building without optional Rust extensions.
    SGLANG_BUILD_RUST_EXTS=none uv pip install --python "$python_bin" \
        --no-build-isolation-package sglang \
        "$source_dir/sglang-$sglang_revision/python"
    uv pip install --python "$python_bin" --target "$project_dir/.cache/cuda-compiler" \
        "cuda-toolkit[nvcc,cccl,curand]==13.0.3"
    # NVIDIA wheels ship lib/libcudart.so.13; SGLang JIT links with -Llib64 -lcudart.
    cuda_root="$project_dir/.cache/cuda-compiler/nvidia/cu13"
    test -f "$cuda_root/lib/libcudart.so.13"
    if [[ ! -e "$cuda_root/lib/libcudart.so" ]]; then
        ln -s libcudart.so.13 "$cuda_root/lib/libcudart.so"
    fi
    if [[ ! -e "$cuda_root/lib64" ]]; then
        ln -s lib "$cuda_root/lib64"
    fi
    "$python_bin" -m pip check
    "$python_bin" - <<'PY'
from pathlib import Path

import torch

print(f"PyTorch {torch.__version__}, CUDA {torch.version.cuda}")
if not Path("/dev/nvidiactl").exists() and torch.cuda.device_count() == 0:
    print("当前容器未挂载 GPU；单卡计算需在有卡模式验证。")
    raise SystemExit(0)
if torch.cuda.device_count() < 1:
    raise SystemExit("PyTorch 未识别到 CUDA 显卡，请检查驱动和实例配置。")
for index in range(1):
    tensor = torch.ones(1, device=f"cuda:{index}")
    tensor.add_(1)
    torch.cuda.synchronize(index)
    print(f"cuda:{index}  {torch.cuda.get_device_name(index)}")
PY
    "$python_bin" -m sglang.launch_server --help > /dev/null

) 2>&1 | tee -a "$log_file"
