#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mkdir -p model logs
exec > >(tee -a logs/model-download.log) 2>&1

base="https://modelscope.cn/models/unsloth/Qwen4-35B-A3B-GGUF/resolve"
revision="6b94cc330b7c7dad0baf05766125191a48269cd8"
download() {
    local path="$1" digest="$2" name="${1##*/}"
    if [[ -f "model/$name" ]]; then
        printf '%s  %s\n' "$digest" "model/$name" | sha256sum --check
        return
    fi
    printf '\n下载 %s\n' "$name"
    aria2c --continue=true --auto-file-renaming=false --file-allocation=none \
        --max-connection-per-server=8 --split=8 --min-split-size=16M \
        --summary-interval=5 --check-integrity=true --checksum="sha-256=$digest" \
        --dir=model --out="$name.part" "$base/$revision/$path"
    mv -- "model/$name.part" "model/$name"
}

if [[ "${1:-}" == "--vision-only" ]]; then
    download 'mmproj-F16.gguf' \
        '3805de49141d2695d7d399ec67766b9f9d9b5f7b00050c1f3e78b3793be77ac6'
    printf '视觉权重已校验。\n'
    exit 0
fi

download 'UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf' \
    'c70ce391c1a6bb464837e52c5c5648292cb48b7ab38fb01b2238ed0676b97cb8'
download 'UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf' \
    '419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4'
download 'MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf' \
    '397b01d27efe1fc0f3f53bafb33f9d4f065cb1c22d7e4b5d042823e03b571f89'
printf '\n模型权重和 MTP 已校验。\n'
