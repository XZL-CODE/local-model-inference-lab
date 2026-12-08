# Qwen4-35B-A3B · AutoDL 双 5090 复现

[吞吐与缓存实测](reports/benchmark.md) · [排错记录](reports/troubleshooting.md)

## 换服务器

将本目录放在 Linux 实例的数据盘上。实机使用 Linux x86_64、Python 3.12.3 和同机两张 RTX 5090 32GB，采集时驱动为 595.71.05。本次实例配置了 180GB 主机内存及本地 SSD。

在 AutoDL 的 Bash 中执行：

```bash
cd /path/to/sglang-dual-rtx-5090
bash download_sglang.sh
mkdir -p logs
set -o pipefail
bash init_env.sh 2>&1 | tee -a ./logs/init.log
```

首次安装时，下载脚本从 SGLang 上游获取固定提交的源码包并校验 SHA-256。若服务器无法访问 GitHub，可在能联网的机器上运行同一脚本，再把生成的 `vendor/sglang-1aa4540.tar.gz` 放到服务器上本目录的 `vendor/`。初始化会再次校验。

确认初始化成功后下载模型权重：

```bash
.venv/bin/python -u download_model.py 2>&1 | tee -a ./logs/download.log
```

脚本从 ModelScope 的固定版本下载 RadixArk/Qwen4-35B-A3B-NVFP4（含视觉权重）。SGLang 启动使用双卡 TP=2，PLE n-gram 表放主机内存。端口为 6006。

## 512K 启动命令

进入 screen 会话后，在项目目录执行。QWEN_API_KEY 填你自己选择的密钥；换新公网实例时建议使用新密钥并同步到 harness。

```bash
cd /path/to/sglang-dual-rtx-5090
set -o pipefail
read -rsp '输入服务 API Key: ' QWEN_API_KEY
echo
export QWEN_API_KEY
QWEN_MAX_RUNNING_REQUESTS=10 bash deploy-512k.sh --enable-cache-report 2>&1 | tee -a ./deploy-512-1.log
```

需要 256K / 4 并发时改用以下命令，同一端口每次只运行一个服务：

```bash
QWEN_MAX_RUNNING_REQUESTS=4 bash deploy.sh --enable-cache-report 2>&1 | tee -a ./deploy-4.log
```

终端实时输出，启动脚本也会在 logs/ 下按启动次数分别记录日志。外层 tee -a 会将不同启动追加到同一个指定文件。两种窗口下总 token 池均由所有请求共享。历史启动脚本忽略尾部选项，归档版已经将 --enable-cache-report 传给 SGLang。流式客户端需请求 usage 并读取 prompt_tokens_details.cached_tokens 才能展示缓存统计。

## 新实例仍需验证的环节

| 过去出现的问题 | 本地部署包已包含的处理 |
|---|---|
| GitHub 代理 429、Rust 或 setuptools 镜像安装失败 | 预先下载并校验固定版本的 SGLang 源码；使用华为云 Python 镜像和项目 .venv；Python HTTP 服务构建跳过可选 Rust 扩展。 |
| Marlin JIT 链接时找不到 -lcudart | 初始化脚本创建 libcudart.so 和 lib64 的兼容链接，部署脚本选择项目内 CUDA 13 编译工具。 |
| 第一条采样请求因缺少 curand.h 退出 | 初始化还会安装 CUDA 13.0.3 的 curand 组件；旧实例已重新编译采样模块并跑通公网流式请求。 |
| 服务端启用前缀复用而面板显示 0% | 本地两个脚本现支持将启动参数传入引擎。历史两份日志里的 enable_cache_report 都是 False。 |

新机器的驱动、可用 GPU、磁盘、镜像可达性和首次 JIT 缓存都会影响部署。Python 依赖没有全部锁定，可用 [旧实例的包版本](reports/dependency-versions.txt) 排查版本差异。不要将一次已预热实例的启动时间当作新机器首次启动的耗时。当前归档版做过本地参数传递测试，尚未在第二台全新实例做端到端复装。

出现 ready 后，实际发送一次带采样的聊天请求，验证完整流式响应。公网 Base URL 使用新实例 **6006** 对应的完整 HTTPS 地址，并在末尾加 /v1；harness 选 OpenAI Chat Completions，模型名 qwen4-35b-a3b。
