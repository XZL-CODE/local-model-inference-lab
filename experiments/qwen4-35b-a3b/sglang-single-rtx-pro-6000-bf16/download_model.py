#!/usr/bin/env python3
"""下载官方 BF16 模型，并核对本地权重分片大小。"""

import json
from pathlib import Path
from urllib.request import urlopen

PROJECT = Path(__file__).resolve().parent
MODEL_ID = "Qwen/Qwen4-35B-A3B"
REVISION = "master"
DESTINATION = PROJECT / "models" / "Qwen4-35B-A3B"


def main() -> None:
    from modelscope import snapshot_download

    manifest_url = (
        f"https://modelscope.cn/api/v1/models/{MODEL_ID}/repo/files"
        f"?Revision={REVISION}&Recursive=true"
    )
    with urlopen(manifest_url, timeout=30) as response:
        files = json.load(response)["Data"]["Files"]
    shards = {
        file["Path"]: file["Size"]
        for file in files
        if file["Path"].endswith(".safetensors")
    }
    if not shards:
        raise RuntimeError("ModelScope 文件清单里没有权重分片。")

    remaining = {
        name: size
        for name, size in shards.items()
        if not (DESTINATION / name).is_file()
        or (DESTINATION / name).stat().st_size != size
    }
    print(
        f"{MODEL_ID} · ModelScope · {len(shards)} 个权重分片，"
        f"共 {sum(shards.values()) / 1e9:.2f} GB，"
        f"尚有 {len(remaining)} 个分片待下载或补齐。",
        flush=True,
    )
    snapshot_download(
        model_id=MODEL_ID,
        revision=REVISION,
        local_dir=str(DESTINATION),
        max_workers=4,
    )
    index = json.loads(
        (DESTINATION / "model.safetensors.index.json").read_text(encoding="utf-8")
    )
    for name in sorted(set(index["weight_map"].values())):
        path = DESTINATION / name
        if name not in shards or not path.is_file() or path.stat().st_size != shards[name]:
            raise RuntimeError(f"权重分片缺失或长度不符：{name}")
    print(f"官方 BF16 模型下载完成：{DESTINATION}", flush=True)


if __name__ == "__main__":
    main()
