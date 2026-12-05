# 用 MoonTestShard 调度仓库自身检查

仓库需要在 Windows 检查标准输入，在 Linux 运行需要共享构建产物的 CLI 检查，同时把通用单测分给较空的运行机。清单使用示例工时作为权重。

1. 计划作业用 MoonBit CLI 读取 `examples/ci-matrix/manifest.json`。
2. Node 适配器将分片转成 GitHub Actions 矩阵。运行机和检查名来自当前仓库的允许列表。
3. 每个矩阵作业执行它被分配的检查。构建和读取构建产物在同一作业内按顺序执行。
4. 每个作业上传 JSON 回执，按执行顺序记录已完成的检查及其耗时。
5. 汇总作业下载同次运行的回执，用原矩阵核对分片、运行机、检查顺序和计时记录，同时按清单核对标签和同机分组。缺失、多余或错配的回执会使工作流失败。
6. 校验通过后上传 `timing-report`，内含 `shard-timings.json`。每项检查列出分片、操作系统、清单估算值 `estimated_ms` 和实测值 `elapsed_ms`，可据此调整下一轮清单里的工时。

实测工时使用单调时钟，按毫秒取整，包含检查内的子进程启动、本地 I/O 及断言。GitHub 排队、安装工具链与上传产物的时间没有计入，机器和缓存状态也会影响测量。

本地预览矩阵 `node scripts/ci-matrix.mjs plan`。在锁定工具链下运行 `node scripts/ci-matrix.mjs local` 可以串行复跑实际检查。每次在 `_build/shard-receipts/local-*/` 中生成 `receipts/` 和 `shard-timings.json`。

## 用历史耗时重新规划

从 GitHub Actions 下载并解压一至 16 份 `timing-report`，在项目根目录运行
`node scripts/ci-matrix.mjs plan "run-a/shard-timings.json" "run-b/shard-timings.json"`。
用 `local` 替换 `plan` 可在本地串行执行重算后的分片并核对回执。

每项检查取各报告中已有实测值的中位数。样本数为偶数时取中间两项的平均值，半毫秒向上取整。0 ms 保留在样本中，最终估算至少为 1 ms。没有实测值的检查仍用清单估算。报告顺序不影响结果。

每份报告须使用当前示例认识的检查和兼容运行机。同一份报告如果包含同组的多项检查，它们必须来自同一台运行机。报告仍可只包含组内部分检查，不同报告中的运行机可以不同。同一报告中的重复检查或超出 0–1,000,000 ms 的测量会报错。矩阵携带每项实际采用的估算，汇总回执据此对照本次测量。默认 GitHub 工作流仍使用清单估算。

本例交付清单、计划与执行适配器、工作流、回执格式和汇总校验。适配器的任务表由接入仓库维护，调度库可以继续用于其他 CI。
