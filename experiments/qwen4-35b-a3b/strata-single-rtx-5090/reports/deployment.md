# 2026-12-08 · 单张 RTX 5090 部署与实测

## 环境和下载

- 实例为 Linux x86_64、Ubuntu 22.04、单张 RTX 5090，驱动 595.71.05，设备报告总显存 32607 MiB；容器内存上限 90 GiB。实测中确认数据盘从 50G 扩展到 120G。
- 使用上游 v0.2.28 发布页中的 Control 0.1.76 和 CUDA 13 引擎 0.1.76。GitHub 直连与签名下载曾超时；环境准备阶段对引擎包续传、分段下载后校验了发布的 SHA-256。引擎 --version 可执行，动态库检查通过；该二进制的 --help 曾在输出帮助时崩溃，随后实际模型服务可运行。[发布页](https://github.com/Niko1221/Strata/releases/tag/v0.2.28)
- ModelScope 仓库为 unsloth/Qwen4-35B-A3B-GGUF，固定 revision 为 6b94cc330b7c7dad0baf05766125191a48269cd8。三个文件分别为 23.02、10.73、1.87 GiB，共 35.62 GiB。aria2 每文件最多八路，下载到 .part 后校验再改名。最后一个文件完成校验。
- 第一片采样时进度 31%，最近 5.5–6.2 MiB/s；第一片随后达到 58%，约 4.5 MiB/s；已进入第二片，约 8 MiB/s。AutoDL 学术加速访问 Hugging Face 的八路抽样共取 64 MiB，用时 14.8 秒，约 4.33 MiB/s；原 ModelScope 下载同时运行。此次没有验证半小时下完的线路。[AutoDL 说明](https://www.autodl.com/docs/network_turbo/)

## 转换、运行与健康状态

第一次转换从第一分片生成 40 层主干、1021 个张量的 trunk40.gguf，将合并的 MTP 层剔出。pack 日志报告 382 项转换：80 项精确、302 项发生舍入，最大绝对误差 0.00781；专家与 PLE 表字节保留。词表 248320，merges 247587。独立 Q8 MTP 转成 dense.bin（1148401664 字节）及 experts.bin（855638016 字节）等运行文件。第二分片供 PLE 直接读取。

本机最新启动配置为 4 槽、默认 high、MTP spec=3、INT8 KV，KV 热驻留 32768，PLE 读入主机 RAM。健康接口返回 status=ok、loaded=true、images=true。GPU 占用 30356/32607 MiB。该数值为单次采样。数据盘 df 报告已用 66G。四个本地脚本的 SHA-256 与服务器逐个一致。

## 实际请求速度

从追加写入的 server.log 抽取 150 条具有完整 token 数、秒数、tok/s、结束原因及取消标记的 done 行，只保留数值和状态。样本来自真实使用，可能跨服务重启。没有导出提示词、回复、图片、访问地址或密钥。[逐条数据](request-samples.csv)

| 纳入条件 | 请求数 | 请求级 tok/s 中位数 | 超过 240 tok/s |
|---|---:|---:|---:|
| 未取消，以 stop 或 length 结束 | 149 | 400.4 | 141/149 |
| 上一组中生成至少 128 tokens | 110 | 394.7 | 107/110 |

150 条中 148 条 stop、1 条 length、1 条取消。速度取引擎服务报告的单请求生成速率，每个请求权重相同。它不包含整个开发任务的工具执行时间，也不能说明四路满载时每路的速度。日志行没有同时记录输入长度、请求推理强度和实时并发，不能归为 Xhigh、256K 满窗或固定四并发专项基准。其他机器的单卡基准另见[公开数据](../../reports/single-rtx-5090-public-reference.md)。

## 实际问题和处理

| 现象 | 定位 | 处理及验证范围 |
|---|---|---|
| Harness 切换模型时报 context compaction failed | 窗口 262144，原 maxTokens=262136，再预留 65536 后无可用输入预算 | 先改为 16384。随后长回答触发单次输出上限，按用户要求改为 65536；保留压缩预留后预算 131072。修改位于本地桌面 harness 配置，与服务器显存分配独立。 |
| 选择推理档位 | harness 菜单还列有 medium。官方模型卡和本机服务端列出的 Qwen4 选项为 off、low、high、xhigh | 默认 high。面板上 Xhigh、385 tok/s 属于单次使用截图，不能作为所有任务的速度。 [模型卡](https://huggingface.co/Qwen/Qwen4-35B-A3B#thinking-control) |
| 读本地图片返回 HTTP 400，提示 without the vision encoder | 检查时 images=false；strata-vision 已安装，model/ 缺视觉投影文件，启动配置未启用视觉 | 增加 --vision-only 和按文件启用视觉的分支。后续核对 mmproj-F16.gguf 大小 899283200 字节，服务端 images=true，配置为 CPU 编码。此项核验覆盖组件及服务状态，未独立判定某张图片的识别正确性。 |
| 跨客户端接入 | 两种客户端拼接的路径不同 | Harness 用公网地址加 /v1，Claude Code 用公网根地址，分别发往 /v1/chat/completions 与 /v1/messages。 |

本次未重新启动服务或重新加载模型。当前窗口配置和最新 4 槽配置已核对；没有进行单请求填满 256K、四路同时长上下文或与双卡 SGLang 同题同采样的对照试验。

## 后续补测：两个真实请求同时生成

读取运行中服务的 /metrics，共 41 个快照。保留相邻快照均恰有两路运行、同一对槽位均为 decoding、提示长度稳定且两个槽位的生成计数都增长的区间。8 个短区间合计 4.056 秒，共生成 1388 tokens，总吞吐 342.2 tok/s，折合每路 171.1 tok/s。对应请求的提示长度为 87094–119242 tokens。另有快照显示两请求在途，但一个仍在读取输入。此处只计算重叠生成时段，不包含等待工具返回的时间。[逐区间实测](dual-request-samples.csv)
