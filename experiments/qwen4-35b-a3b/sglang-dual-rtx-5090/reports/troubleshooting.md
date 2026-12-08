# Qwen4-35B-A3B 部署与排错时间线

环境为 AutoDL Linux x86_64、Ubuntu 22.04、Python 3.12、两张 RTX 5090 32GB。模型使用 RadixArk NVFP4 权重，SGLang 采用双卡张量并行。以下按处理顺序记录。12 月 7 日和 8 日早期故障来自当时的终端输出及实机检查；后两次运行的性能统计只取自指定的两份脱敏日志。[运行数据及口径](benchmark.md)

## 12 月 7 日：安装与无卡验证

| 现象 | 排查与处理 | 验证结果 |
|---|---|---|
| 从 GitHub 加速代理安装 SGLang，git clone 返回 429 | 将官方 Qwen4 配方指定提交 1aa4540dc6805eb907f904d16592c15707f98b76 的源码归档至 vendor/；初始化改为校验 SHA-256 后本地安装 | 服务器校验通过；本地源码安装不再依赖该次 Git 克隆 |
| Rust 镜像对 1.92.0 版本清单返回 404 | 当时改用 RsProxy 获取工具链 | rustc 1.92.0 安装成功。最终 Python HTTP 服务构建使用 SGLANG_BUILD_RUST_EXTS=none，跳过可选 Rust 扩展 |
| 隔离构建提示找不到 setuptools>=61.0 | 在实例上检查索引，改用华为云 Python 镜像；用 uv 安装构建依赖及服务包，避免重复构建环境 | pip check 通过，PyTorch 2.14.1+cu130、ModelScope 1.40.3、SGLang Qwen4 配置可导入 |
| 非交互 SSH 找不到 python3；无卡实例没有可用 GPU | 复用项目 .venv，首次创建时支持 AutoDL 的 Conda Python 路径。在数据盘单独安装 CUDA 13.0.3 工具链 | nvcc 13.0.88 成功编译 SM120 cubin；这一阶段仅验证编译和软件导入 |
| 确认模型来源、模态及放置 | 下载脚本使用 ModelScope 固定版本；随后在有权重的实例检查索引及分片 | 11 个权重分片，索引含 333 个视觉张量，图像和视频处理器配置存在。实际进程启用 --ple-offload-embedding，n-gram 表放主机内存；图片、视频的 harness 链路未做验收 |

## 12 月 8 日：从服务启动到首条真实请求

| 顺序 | 现象 | 原因、处理与复核 |
|---|---|---|
| 1 | deploy.sh 提示缺少 QWEN_API_KEY | 新 shell 没有导出服务密钥。启动进程和 harness 使用相同密钥，公网地址指向实例 6006 的映射并以 /v1 结尾。 |
| 2 | Marlin JIT 构建报 cannot find -lcudart | nvcc 编译已完成，链接器查找 lib64/libcudart.so；CUDA wheel 实际提供 lib/libcudart.so.13。补齐 lib64 → lib 和 libcudart.so → libcudart.so.13，写入 init_env.sh；在两张卡上加载对应 JIT 模块成功。 |
| 3 | 首次启动几分钟内 /health 连接被拒绝 | 服务仍在分配缓存、编译和运行 FlashInfer autotune。编译进程持续工作，首次预热聊天 HTTP 200，服务随后报告 ready。 |
| 4 | harness 请求时报公网 404；服务器随后出现 ninja 错误、NCCL Broken pipe，两卡显存回落 | 核对完整公网映射和密钥，/v1/models 曾返回 200。取此次崩溃首个编译错误，FlashInfer 的 sampling.cuh 找不到 curand.h；随后工作进程退出，端口停止服务。将 curand 加入项目 CUDA 编译工具链，重新生成 sampling.so。通过公网以非零温度、流式 Chat Completions 请求收到 HTTP 200、正文 OK 及结束标志。 |
| 5 | 要求由使用者重新启动 | 停止验证用 screen 会话，检查 6006 可绑定、每卡显存回落到 2 MiB；随后由使用者启动。部署脚本经 tee 将标准输出和错误输出同时送至终端和 logs/。 |
| 6 | 前端任务提示 Malformed Qwen4 tool call: text outside a parameter | 服务端解析单次工具调用失败，后续请求继续解码，/health 返回 200。会话中的第 30 步未取得可执行的调用；已写出的唱片作品在本地自动验收为 40/40。未记录原始模型文本，无法仅凭该错误区分模型格式偏差和解析器兼容性。 |
| 7 | harness 面板显示缓存命中 0% | 对齐一次 7 步请求，130413 个输入 token 中实际复用 111360 个，约 85.4%。两份归档日志均显示 enable_cache_report=False。旧脚本未传递末尾参数。已在两个脚本的函数调用和服务入口补传参数，验证参数传递并同步服务器；当时读取的旧日志仍为 False。归档中没有新版启动后 True 的记录。 |
| 8 | 从 256K 切换到 512K | deploy-512k.sh 同时将 context-length、max-total-tokens 改为 524288。实际日志分别记录 262144/4 与 524288/10 的窗口和最大并发。后者最高观察到三路同时解码；两份日志没有证明单个请求吃满 512K。 |

新实例的安装、启动方式和验收条件见[部署说明](../README.md)。原记录中的两项 CUDA 修复已写入脚本，尚未在第二台全新实例完成端到端复装。
