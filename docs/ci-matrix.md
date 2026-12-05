# 用 MoonTestShard 调度仓库自身检查

仓库需要在 Windows 检查标准输入，在 Linux 运行需要共享构建产物的 CLI 检查，同时把通用单测分给较空的运行机。清单使用示例工时作为权重。

1. 计划作业用 MoonBit CLI 读取 `examples/ci-matrix/manifest.json`。
2. Node 适配器将分片转成 GitHub Actions 矩阵。运行机和检查名来自当前仓库的允许列表。
3. 每个矩阵作业执行它被分配的检查。构建和读取构建产物在同一作业内按顺序执行。
4. 每个作业上传 JSON 回执，按实际执行顺序列出已完成的检查。
5. 汇总作业下载同次运行的回执，用计划作业输出的矩阵核对每个分片、运行机 ID 和检查顺序。发现缺失分片、多余回执或漏跑、重跑、错分检查时，会给出错误并使工作流失败。

本地预览矩阵 `node scripts/ci-matrix.mjs plan`。在锁定工具链下运行 `node scripts/ci-matrix.mjs local` 可以串行复跑实际检查，每次在 `_build/shard-receipts/local-*/` 中生成新回执并执行同样的汇总校验。

本例交付清单、计划与执行适配器、工作流、回执格式和汇总校验。适配器的任务表由接入仓库维护，调度库可以继续用于其他 CI。
