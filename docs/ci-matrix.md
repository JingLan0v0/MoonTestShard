# 用 MoonTestShard 调度仓库自身检查

仓库需要在 Windows 检查标准输入，在 Linux 运行需要共享构建产物的 CLI 检查，同时把通用单测分给较空的运行机。清单使用示例工时作为权重。

1. 计划作业用 MoonBit CLI 读取 `examples/ci-matrix/manifest.json`。
2. Node 适配器将分片转成 GitHub Actions 矩阵。运行机和检查名来自当前仓库的允许列表。
3. 每个矩阵作业执行它被分配的检查。构建和读取构建产物在同一作业内按顺序执行。
4. 每个作业上传 JSON 回执，列出已完成的检查。

本地预览矩阵 `node scripts/ci-matrix.mjs plan`。在锁定工具链下运行 `node scripts/ci-matrix.mjs local` 可以串行复跑实际检查，回执位于 `_build/shard-receipts/`。

本例交付清单、计划与执行适配器、工作流和回执格式。适配器的任务表由接入仓库维护，调度库可以继续用于其他 CI。
