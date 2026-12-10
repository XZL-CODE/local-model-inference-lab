# Qwen4-35B-A3B BF16 · 单张 RTX PRO 6000 96 GB

本次实验在 Linux 上使用 SGLang，张量并行度为 1。模型权重、KV 缓存和 QSA 索引均为 BF16，PLE 嵌入表卸载到主机内存。实测机器配有 116 GB 主机内存和 250 GB 数据盘。

## 准备权重和环境

在本实验目录的 Bash 终端运行以下命令。模型下载和环境安装可以在未挂载 GPU 时进行，分别使用本目录里的独立虚拟环境。

```bash
bash download_model.sh
```

下载脚本从 ModelScope 的 `Qwen/Qwen4-35B-A3B` 获取权重，按索引核对分片大小。实验当天使用 `master` 分支，该分支会更新。当天权重索引的 SHA-256 见[推理实测](reports/benchmark.md)。中断后可在同一目录重跑下载脚本。

两套 SGLang 实验使用同一份固定提交的源码。保留仓库目录结构时，可复用双卡目录的下载脚本，将校验通过的包放到当前实验目录：

```bash
bash ../sglang-dual-rtx-5090/download_sglang.sh
mkdir -p vendor
cp ../sglang-dual-rtx-5090/vendor/sglang-1aa4540.tar.gz vendor/
bash init_env.sh
```

如果部署机只能离线获取 SGLang 源码，可先在联网机器上运行下载脚本，再将同名压缩包传到部署机的 `vendor/` 并执行 `bash init_env.sh`。初始化会再次校验源码包，Python 和 CUDA 依赖仍通过软件源安装。

## 启动推理服务

在已挂载 GPU 的终端中输入服务密钥：

```bash
read -rsp '服务 API Key: ' QWEN_API_KEY
echo
export QWEN_API_KEY
```

基线配置默认使用 131072 token 上下文、单并发：

```bash
bash deploy.sh --enable-cache-report
```

停止基线服务后，可用同一端口运行实测使用的 262144 token、单并发 MTP 配置：

```bash
QWEN_CONTEXT_LENGTH=262144 bash deploy-mtp.sh --enable-cache-report
```

服务使用 OpenAI 兼容接口，端口为 6006，Base URL 以 `/v1` 结尾，模型名为 `qwen4-35b-a3b-bf16`。日志写入 `logs/`。上下文配置、共享 token 池和调度器实际并发上限见实测报告。

- [基线与 MTP 的吞吐、容量和排错](reports/benchmark.md)
- [过山车设计器与仓储 AMR 调度的开发任务复测](reports/coding-evaluation.md)
- [实机 Python 依赖版本](reports/dependency-versions.txt)
