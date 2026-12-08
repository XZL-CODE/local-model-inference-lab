#!/usr/bin/env python3
"""Download the NVFP4 checkpoint and tokenizer into the project directory."""

from pathlib import Path


PROJECT_DIR = Path(__file__).resolve().parent
REPO_ID = "RadixArk/Qwen4-35B-A3B-NVFP4"
REVISION = "bccb3d957c23761ea00833b7c3912af3de71a805"


def main() -> None:
    from modelscope import snapshot_download

    destination = PROJECT_DIR / "models" / REPO_ID.split("/")[-1]
    snapshot_download(
        model_id=REPO_ID,
        revision=REVISION,
        local_dir=str(destination),
        cache_dir=str(PROJECT_DIR / ".cache" / "modelscope"),
    )
    print(f"模型下载完成：{destination}")


if __name__ == "__main__":
    main()
