#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$root/control"
mkdir -p "$root/logs"
exec > >(tee -a "$root/logs/model-prepare.log") 2>&1
model="$root/model"
out="$model/runtime"
if [[ -d "$out" ]]; then
    echo "已存在转换后的模型：$out"
    exit 0
fi
stage="$(mktemp -d "$model/.prepare.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
src="$model/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf"
draft="$model/mtp-Qwen4-35B-A3B-Q8_0.gguf"
test -s "$model/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf"
test -s "$draft"
python/bin/python3 -u tools/qwen4_split_gguf.py --gguf "$src" --out "$stage/trunk40.gguf"
python/bin/python3 -u tools/iq_pack.py --gguf "$stage/trunk40.gguf" --out "$stage/pack" --compat-bf16
python/bin/python3 -u tools/mtp_qwen4_rt.py --gguf "$draft" --out "$stage/mtp-rt"
python/bin/python3 - "$stage" <<'PY'
import sys
from pathlib import Path
from strata_control.qwen4_family import write_uniform_profile

stage = Path(sys.argv[1])
write_uniform_profile(stage / "expert-profile.bin")
for name in ["dense.bin", "dense.txt", "experts.bin", "experts.txt"]:
    assert (stage / "mtp-rt" / name).stat().st_size > 0, name
assert (stage / "pack/tokenizer/vocab.json").is_file()
PY
mv -T -- "$stage" "$out"
printf '准备完成：%s\n' "$out"
