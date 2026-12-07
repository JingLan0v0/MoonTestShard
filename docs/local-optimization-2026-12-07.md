# 本地优化验证记录

> This file records the local stage before upload. The subsequent publication is recorded in [acceptance evidence](acceptance.md).

记录日期为 2026-12-07。

## 基线与当前候选

远端 main 基线为 75e07fdcf3bd1b1b10d5dd6adacab459a547701e。本轮代码提交为 0ff889eda288b8f28c2ae6caea158ca69be5bc95。
本地候选版本为 0.1.47。GitHub 和 Mooncakes 中的上一已发布版本为 0.1.46。
本轮交付仅含本地提交、测量、测试和离线发布预检。

## 改动

至少 64 个任务时预分配任务 ID 去重表，减少大任务集校验的扩容。小任务集继续采用原有构建路径。

## 测量

在同一个 Node.js 进程中加载两份 Release 产物。输入和准备步骤相同，预热 1,000 次后进行 31 批交替顺序采样。计时覆盖 API 操作，JSON 解析等前置步骤位于计时之外。

| 样例 | 基线中位毫秒 | 候选中位毫秒 | 变化 |
| --- | --- | --- | --- |
| validate-plan-8-0-2 | 0.002968 | 0.002894 | -2.48% |
| validate-plan-1024-0-1 | 0.313030 | 0.277315 | -11.41% |
| validate-plan-1024-108-1 | 2.705363 | 2.645268 | -2.22% |
| validate-plan-1024-0-16 | 0.582958 | 0.522163 | -10.43% |
| validate-plan-1024-108-16 | 2.979783 | 2.844183 | -4.55% |

使用的 Node.js 版本为 v24.14.0，CPU 为 Intel(R) Core(TM) i9-14900HX。
共完成 369 组基线与候选结果对照，结果一致。性能收益仅适用于这里列出的输入。
短操作的批间抖动较大，保留了全部原始样本。小样例的单次中位数变化不作为速度收益或通用吞吐承诺。

## 本轮实际执行

Debug 和 Release 各 8 项单元测试及 22 份命令行样例通过。本机真实执行 3 个分片、4 项检查，收据、时间历史、目录别名与重试测试通过。

moon fmt --check、moon check、moon info、完整验证脚本和包构建均已执行。生成的公共 API 签名与基线相同。
发布前源码归档的 50 个文件与代码提交逐项一致，解包后的验证通过。
该代码归档 SHA-256 为 374ca79790a89447bed0c17dff260afe3bf2cb2f808fe1e2b858e79b3597b59a。此处绑定的是上述代码提交，后续纯记录提交会生成不同的本地包校验值。

## 环境问题与恢复

Git 网络克隆遇到证书凭据和连接重置问题。隔离副本由缓存 Git 对象创建，每个 HEAD 均与实时 GitHub main 的完整 SHA 核对一致。
MoonJMES 官方向量下载受到网络限制后，使用既有缓存中的 15 个文件重新执行本轮测试。每个文件的 SHA-256 均按仓库固定清单验证。
MoonTestShard 目录别名测试首次遇到 Windows EPERM。提权重试曾因自动审批额度限制未能执行，审批恢复后重新执行并通过。

## 复现与证据

本轮根目录为 C:\Users\XJY\Desktop\MoonBit现有项目\优化验证-20261207-184205。
在本轮根目录执行 node measure.mjs MoonTestShard 可重新测量。
执行 python -X utf8 local_verify.py MoonTestShard 可重新验证，目录别名测试需要允许本机创建目录联接。
原始采样与输入哈希位于 evidence/MoonTestShard-benchmark.json，输入文本位于 evidence/inputs，命令日志位于 evidence/MoonTestShard。
检查远端状态的记录位于 evidence/remote-state.json。
