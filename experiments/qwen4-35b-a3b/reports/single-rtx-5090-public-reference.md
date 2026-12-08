# 单张 RTX 5090：Qwen4-35B-A3B 公开数据

本地两份归档日志均为双卡。以下为来自不同作者的单卡记录。速度口径、量化格式、思考和推测解码设置不同，不构成同配置引擎排名。

| 来源与配置 | 测试负载 | 指标 |
|---|---|---|
| Strata v0.2.27，5090 32GB、62.2 GiB RAM、PCIe 5.0 ×16，UD-Q4_K_XL + Q8 MTP，INT8 KV，32K KV 热驻留，全部专家在卡上，PLE 在 RAM | 128K 配置、单 slot、关闭思考、贪心采样、三次测速 | 短聊解码中位数 380.2 tok/s，六轮模拟 agent 后续解码 383.5 tok/s、缓存命中 70.65%。全新 32K 输入预填充 11023.3 tok/s。此提交没有质量评测、四路并发或实际满 128K 输入的速度记录。 |
| SGLang，单张桌面 5090，RadixArk NVFP4、主机 RAM 存 PLE、NEXTN | 单并发合成请求，8192 输入、1024 输出 | 端到端输出吞吐 248.74 tok/s，首 token 延迟中位数 1.381 秒，显存峰值 27.72 GiB。 |
| Strata v0.2.26 发布说明，UD-Q4_K_XL | 32GB 卡和 96GB 卡上的 1M 上下文藏句检索 | 报告 3/3 找到；未给出单张 5090 在该长度下的解码速度、复杂代码正确率或四路并发。该版本另列原生 .strata 格式 512K 上限。 |

来源：[Strata 单卡原始提交与限制](https://github.com/Niko1221/Strata/pull/8521) · [SGLang 官方 5090 配方及测速](https://docs.sglang.io/cookbook/autoregressive/Qwen/Qwen4-35B-A3B) · [Strata 长上下文发布说明](https://github.com/Niko1221/Strata/releases/tag/v0.2.26)。

Strata 的 Qwen4 多 slot 文档另有 256K 总预算、4 路各 64K 的记录，硬件为三张 V100。这个例子说明该配置的容量分配；单张 5090 跑四路的吞吐、每路上下文容量和 High/Xhigh 模式下的速度仍需单卡验证。[Qwen4 多 slot 配置](https://github.com/Niko1221/Strata/blob/v0.2.28/docs/QWEN4_35B.md)
