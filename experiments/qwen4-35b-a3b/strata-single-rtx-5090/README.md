# Qwen4-35B-A3B · Strata 单卡部署

本次使用一张 RTX 5090 32GB，模型为 Unsloth UD-Q4_K_XL GGUF，配 Q8_0 MTP。端口 6006，API 模型名为 `qwen4-35b-a3b-ud-q4_k_xl`。 [实机记录与排错](reports/deployment.md) · [脱敏请求采样](reports/request-samples.csv)

[Three.js 双客户端测试：运行过程与独立复核](reports/threejs-client-comparison.md)

## 从新实例复现

把本目录下四个 .sh 文件放进同一工作目录。首次部署顺序如下，每条成功后再执行下一条：

```bash
cd /path/to/strata-single-rtx-5090
bash init_env.sh
bash download_model.sh
bash prepare_model.sh
```

[环境脚本](init_env.sh) 安装 aria2 并校验 Control、CUDA 13 引擎包。[下载脚本](download_model.sh) 从 ModelScope 固定版本下载两个主模型分片及 Q8 MTP，支持断点续传并校验 SHA-256。[转换脚本](prepare_model.sh) 生成 model/runtime/。保留整个 model/ 后，日常重启可直接进入下一步。

需要读取图片时额外执行一次：

```bash
bash download_model.sh --vision-only
```

它只下载 mmproj-F16.gguf。已转换的主模型可以复用；启动脚本会检查文件并启用 CPU 视觉编码器。

## 启动、验证与接入

在 Bash 的 screen 会话里运行。输入密钥一次，后续启动沿用本终端的环境变量：

```bash
cd /path/to/strata-single-rtx-5090
read -rsp '服务 API Key: ' QWEN_API_KEY && echo
export QWEN_API_KEY
set -o pipefail
QWEN_MAX_RUNNING_REQUESTS=4 bash deploy.sh 2>&1 | tee -a ./deploy-4.log
```

单用户单路可将 4 改为 1。[启动脚本](deploy.sh) 默认一槽，允许 1 至 4 槽；配置的总上下文为 262144 tokens。终端同步输出；服务日志在 logs/server.log，引擎日志在 logs/engine.log。首次读图前先检查健康状态：

```bash
curl -fsS http://127.0.0.1:6006/health
```

检查 loaded、images、max_context 和 model。使用 AutoDL 控制台中**当前实例的 6006 映射地址**，保留 HTTPS 和公网端口。密钥仅填入客户端。

| 客户端 | 协议 | 地址与配置 |
|---|---|---|
| DeepSeek Harness | OpenAI Chat Completions | 公网地址末尾加 /v1，模型名使用本页首段的名称，API Key 与服务一致。 |
| Claude Code | Anthropic Messages | ANTHROPIC_BASE_URL 填公网地址根，不加 /v1；ANTHROPIC_AUTH_TOKEN 取服务密钥。用户已反馈接入成功。 |

在本地 Mac 的终端中，若已设置服务用的 QWEN_API_KEY，可以这样启动 Claude Code：

```bash
export ANTHROPIC_BASE_URL='https://inference.example.com'
export ANTHROPIC_AUTH_TOKEN="$QWEN_API_KEY"
claude --model 'qwen4-35b-a3b-ud-q4_k_xl'
```
