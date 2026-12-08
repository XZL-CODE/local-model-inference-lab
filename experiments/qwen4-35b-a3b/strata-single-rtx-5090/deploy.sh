#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
umask 077
mkdir -p logs
exec > >(tee -a logs/server.log) 2>&1
: "${QWEN_API_KEY:?请先在本终端设置并导出 QWEN_API_KEY}"
export STRATA_API_KEY="$QWEN_API_KEY"
slots="${QWEN_MAX_RUNNING_REQUESTS:-1}"
case "$slots" in
    1|2|3|4) ;;
    *) echo "单卡配置支持 1 至 4 个并发槽位" >&2; exit 1 ;;
esac
if [[ ! -s model/runtime/mtp-rt/experts.bin ]]; then
    echo '请先执行 bash download_model.sh 和 bash prepare_model.sh' >&2
    exit 1
fi
export LD_LIBRARY_PATH="$PWD/engine:$PWD/engine/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
config="$(mktemp logs/server-config.XXXXXX)"
control/python/bin/python3 - "$slots" "$config" <<'PY'
import json
import sys
from pathlib import Path

config = {
    "model_name": "qwen4-35b-a3b-ud-q4_k_xl",
    "arch": "qwen4exp_q4_lite",
    "backend": "cuda",
    "gpu": 0,
    "parallel": int(sys.argv[1]),
    "cwd": str(Path.cwd()),
    "exe": "engine/strata",
    "tokenizer": str(Path("model/runtime/pack/tokenizer").resolve()),
    "log": str(Path("logs/engine.log").resolve()),
    "engine_ready_s": 540,
    "drafting": "mtp",
    "reasoning_effort": "high",
    "args": [
        "--pack", "model/runtime/pack",
        "--native", "model/runtime/trunk40.gguf",
        "--native-dense-gguf", "model/runtime/trunk40.gguf",
        "--ple-gguf", "model/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf",
        "--ple-io", "ram",
        "--expert-profile", "model/runtime/expert-profile.bin",
        "--expert-cache", "auto",
        "--prefill", "4096",
        "--max-context", "262144",
        "--kv", "int8",
        "--kv-resident", "32768",
        "--vram-reserve-mib", "512",
        "--mtp", "model/runtime/mtp-rt",
        "--spec", "3",
        "--spec-min-p", "0.5",
    ],
}
projector = Path("model/mmproj-F16.gguf")
if projector.is_file():
    config["vision"] = {
        "exe": str(Path("engine/strata-vision").resolve()),
        "model": str(Path("model/runtime/trunk40.gguf").resolve()),
        "mmproj": str(projector.resolve()),
        "gpu": False,
    }
    config["args"].append("--vision")
Path(sys.argv[2]).write_text(json.dumps(config, indent=2))
PY
exec control/python/bin/python3 -u control/serve/server.py --engine strata \
    --config "$config" --host 0.0.0.0 --port 6006 --offline
