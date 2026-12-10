# MoonTestShard

MoonTestShard 根据历史耗时、运行机标签和同机分组，把测试任务分配给一组 CI 运行机。结果包含每台机器的任务、预计耗时、使用默认耗时的任务以及完工时间下界。

## 快速运行

```sh
moon build cmd/main --target js --release --deny-warn
node _build/js/release/build/cmd/main/main.js examples/parallel.json
node _build/js/release/build/cmd/main/main.js examples/colocation.json
node _build/js/release/build/cmd/main/main.js examples/rebalance.json
node _build/js/release/build/cmd/main/main.js examples/exchange.json
node _build/js/release/build/cmd/main/main.js examples/alternate-seed.json
node _build/js/release/build/cmd/main/main.js examples/tied-workers.json
node _build/js/release/build/cmd/main/main.js examples/tied-workers-split.json
node _build/js/release/build/cmd/main/main.js examples/relocation-chain.json
node _build/js/release/build/cmd/main/main.js examples/repeated-relocation-chain.json
node _build/js/release/build/cmd/main/main.js examples/two-runner-budget.json
node _build/js/release/build/cmd/main/main.js examples/disjoint-runner-budget.json
node _build/js/release/build/cmd/main/main.js examples/two-runner-budget-wide.json
node _build/js/release/build/cmd/main/main.js examples/two-runner-budget-halves.json
node _build/js/release/build/cmd/main/main.js examples/two-runner-budget-indexed.json
node _build/js/release/build/cmd/main/main.js examples/over-budget.json
node _build/js/release/build/cmd/main/main.js examples/overlapping-pools.json
node _build/js/release/build/cmd/main/main.js examples/indivisible-pool.json
node _build/js/release/build/cmd/main/main.js examples/indivisible-overlap.json
node _build/js/release/build/cmd/main/main.js examples/duration-granularity.json
node _build/js/release/build/cmd/main/main.js examples/pool-duration-granularity.json
node _build/js/release/build/cmd/main/main.js examples/cross-pool-duration-granularity.json
node _build/js/release/build/cmd/main/main.js examples/infeasible.json
```

| 样例 | 预期结果 |
|---|---|
| `parallel.json` | 两台机器预计各用 100 ms，退出 0 |
| `colocation.json` | 同组任务进入 GPU 运行机，并记录默认耗时，退出 0 |
| `rebalance.json` | 移动浏览器任务组和一个编译检查，预计完工时间从初始方案的 24 ms 降至 18 ms，退出 0 |
| `exchange.json` | 单向整组移动无法缩短耗时。互换构建组和浏览器组后，预计完工时间从 30 ms 降至 27 ms，退出 0 |
| `alternate-seed.json` | 两种初始分配分别尝试调整，选出的方案预计用时 28 ms，满足预算。旧版只调整其中一个方案，需要 33 ms |
| `tied-workers.json` | 两台运行机预计同时在 16 ms 完成。各移出一组到同一台符合条件的运行机后，预计完工时间降至 14 ms 并满足预算，退出 0 |
| `tied-workers-split.json` | 两台并列最忙的运行机分别移出一组，交给不同且符合条件的运行机，预计完工时间从 21 ms 降至 18 ms，达到预算并退出 0 |
| `relocation-chain.json` | 最忙的运行机转出一组，接收方同时转出另一组腾出余量，预计完工时间从 28 ms 降至 25 ms，达到预算并退出 0 |
| `repeated-relocation-chain.json` | 两段式转移发现后续可行调整，将预计完工时间从 106 秒降到 93 秒，达到预算并退出 0 |
| `two-runner-budget.json` | 两台运行机的初始调度预计需要 31 ms。搜索可行分配后，两台运行机各预计用时 29 ms，达到预算并退出 0 |
| `disjoint-runner-budget.json` | 两台 Linux 运行机重新分配各自的任务，把预计完工时间从 31 秒缩短至 29 秒。独立的 Windows 运行机仍预计用时 12 秒，退出 0 |
| `two-runner-budget-wide.json` | 17 个整组任务可在两台运行机之间调配。搜索后预计完工时间为 2,907 ms，达到预算并退出 0 |
| `two-runner-budget-halves.json` | 21 个可调配任务组用尽首轮搜索额度后，分半搜索找到 1,303,975 ms 的预算内方案，退出 0 |
| `two-runner-budget-indexed.json` | 30 个可调配任务组按工时索引进行预算搜索，两台运行机各用 32,079 ms，达到预算并退出 0 |
| `over-budget.json` | 预算 74 ms，受限运行机下界 100 ms，退出 1 |
| `overlapping-pools.json` | 3 台有资格的机器必须承担 140 ms，完工下界从 36 ms 提高到 47 ms，证明 45 ms 预算无法达到，退出 1 |
| `indivisible-pool.json` | 3 个 40 ms 的整组任务只能分给两台 GPU 运行机。至少一台要执行两组，下界为 80 ms，证明 70 ms 预算无法达到，退出 1 |
| `indivisible-overlap.json` | 4 个不可拆分的任务组只能交给重叠集合中的 3 台运行机，完工下界为 70 ms，证明 69 ms 预算无法达到，退出 1 |
| `duration-granularity.json` | 所有任务组的估算都是 60 秒的倍数，下界从 150 秒提高到 180 秒，证明 150 秒预算无法达到，退出 1 |
| `pool-duration-granularity.json` | 两台 GPU 运行机承担的整组工时均为 60 秒的倍数。即使 CPU 上有一个 1 ms 的检查，GPU 池的下界仍可从 150 秒提高到 180 秒，退出 1 |
| `cross-pool-duration-granularity.json` | 跨运行机集合的 1 ms 检查把两个 GPU 运行机和备用机连在一起。两个 GPU 运行机仍须承担三组独立工时，下界从 150 秒提高到 180 秒，退出 1 |
| `infeasible.json` | 同一组的标签要求无法同时满足，退出 2 |

请求包含 `workers` 和 `jobs`。运行机有 `id` 和可选的 `labels`，任务有 `id`、可选 `duration_ms`、`requires` 与 `group`。缺少耗时的任务使用 `default_duration_ms`，默认 1000 ms。可选的 `budget_ms` 决定是否报告超出预算。用 `-` 可从标准输入读取。库入口为 `read_request`、`plan` 和 `report`。

## 计划范围

每个请求最多 1024 个任务和 32 台运行机。每台机器内的任务按顺序运行，各台机器可并行。计划先尝试优先分配可用运行机较少的组。各组可用运行机数量不同时，也会在首个方案高于下界的情况下尝试按耗时从长到短分配。先调整初始完工时间更短的方案，初始时间相同则优先调整按可用运行机数量分配的方案。若仍高于下界，再调整另一个方案，且只有预计完工时间确实缩短时才更换。每个方案最多调整 16 轮。每轮先尝试把唯一最忙运行机上的任务组整体转移到有资格的运行机。若单向移动无法缩短预计完工时间，则按固定顺序检查最多 2048 对任务组，寻找双向符合标签要求且能缩短预计完工时间的互换。选定方案后，如果恰有两台运行机并列最忙且预计完工时间高于下界，则另外检查最多 2048 对任务组。优先把两组移到同一台符合要求的运行机。如果无法以此缩短预计完工时间，则尝试把两组分别移到不同的合格运行机。若最轻的合格接收机也无法改善当前结果，跳过该对任务组的对应接收检查。只有预计完工时间缩短时才接受。下界包含总工时、最大同机组和受限运行机的吞吐量约束。同一组运行机上的整组任务也会推高下界。比如三个任务组只能交给两台运行机，至少一台要执行两组。调度器也会合并相互重叠的受限运行机集合来核算它们必须共同承担的工时，并对只能在合并集合内分配的任务组计算不可拆分的下界。除了检查完整的连通集合，还按固定顺序检查最多 512 对受限集合，计算相交集合的并集下界，避免附带少量任务的运行机掩盖局部积压。各运行机的预计耗时是整组工时之和，因此下界还会取为不小于原值的最小工时公约数倍数。报告也对受限运行机集合单独做相同计算。遇到不同集合重叠时，还会单独对可用运行机完全相同的任务计算工时倍数下界。计划耗时来自输入估计。算法是确定性启发式，下界只有在超过预算时才能证明在给定估计与约束下无法达标。

在常规调整结束后，若仍有一台运行机独占最高负载且计划耗时高于下界，调度器会检查最多 2048 对任务组，尝试让接收方转出自己的一个任务组，再接收最忙运行机转出的任务组。两次转移均须符合运行机标签，且只有预计完工时间缩短才采用。一次成功转移后，调度器可继续检查有无可行的后续转移，最多进行四轮。达到下界或找不到可缩短工时的组合时结束。

当运行机数量至多为 12 且不同的可用运行机组合足够多时，调度器预先汇总各子集需承担的工时，以减少下界计算中的重复扫描。其他清单复用已汇总的运行机组合工时。组合较多时，扫描可以跳过运行机数量超过查询集合的组合。

方案超过明确给定的预算时，若预算达到下界，调度器会对独立的双运行机组尝试重新分配。独立组的任务只可在这两台运行机上执行，两台运行机也无法接收组外任务。搜索前扣除固定分配的任务工时。其余任务组只能按整组分配，所以分给其中一台运行机的总工时必须是这些任务组工时的最大公约数的倍数。预算允许的范围内若无这样的倍数，调度器直接保留已有分配。最多 16 个任务组可以在两台运行机之间调配时，枚举整组分配。组数更多时，复用已找到的工时组合，最多尝试 65,536 次状态扩展。调度器用可调配任务组工时的最大公约数缩小索引范围。范围可用至多 65,536 个位置表示时，按工时的整倍数直接索引已找到的组合。搜索找到可行方案即停止。首轮达到计算量上限且有 17 至 28 个可调配任务组时，再将这些组分成两半，每半最多枚举 16,384 个工时组合。有合适的两半组合就重新分配，否则保留先前的方案。超过 28 个可调配任务组时，首轮用尽额度后保留先前的方案。

当所有任务组都能交给任意运行机时，调度器直接从已排序工时计算下界。工作量较大的同类运行机清单用一个小型选择树追踪最轻的运行机，工时相同仍按运行机顺序选择。

同一份清单中，如果多个任务组符合完全相同的运行机条件，调度器复用可用运行机列表，并保持按运行机 ID 决定平局的顺序。空标签列表和单标签列表可直接校验，无需创建用于检测重复标签的表。

## 本地验证

安装 `toolchain.json` 锁定的 MoonBit 与 Node.js 后，运行 `node scripts/verify.mjs`。脚本执行 Debug、Release 单测和命令行样例，生成 `_build/verification-summary.json` 和本地发布包。验收证据见 [docs/acceptance.md](docs/acceptance.md)。

## Mooncakes 安装

在使用方项目执行 `moon add JingLan0v0/testshard@0.1.57`，然后在 `moon.pkg` 中导入 `"JingLan0v0/testshard"`。

[Mooncakes 0.1.57](https://mooncakes.io/docs/JingLan0v0/testshard@0.1.57) · [发布与验证记录](docs/acceptance.md)

## GitHub Actions 实例

查看[实际分片、矩阵调度和回执示例](docs/ci-matrix.md)。
