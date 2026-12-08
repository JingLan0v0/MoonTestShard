# Local optimization verification: MoonTestShard 0.1.48

> This file records the local stage before upload. The subsequent publication is recorded in [acceptance evidence](acceptance.md).

Date: 2026-12-08. This section records local checks before publication. Online publication is tracked separately in acceptance.md.

Placement preparation uses one preallocated result array. Every batch still intersects all label requirements, reports the same first infeasible batch and uses the original sorting and tie breakers.

Baseline: `3bcaa1af74aaa6be74ef2bfacda2b7ae489e3d1f`.
Code commit: `4b252f585af7d72edf625fb323c181bf95028556`.

Exact baseline comparisons: 400; independent expected-output checks: 0.
Debug and Release verification, CLI scenarios, format/check, API signature comparison and clean extraction verification passed. Unit totals per mode: 9.

## Release benchmark

Node.js v24.14.0; Intel(R) Core(TM) i9-14900HX. Parsed/prepared inputs, startup and parsing excluded. 1,000 warmups; 31 alternating batches. Milliseconds per operation. These are local results for the listed workloads.

| Workload | Batch size | Baseline ms | Candidate ms | Change |
| --- | ---: | ---: | ---: | ---: |
| plan-8-2-false | 1000 | 0.002733300 | 0.002676000 | -2.10% |
| plan-1024-1-false | 30 | 0.265653333 | 0.251913333 | -5.17% |
| plan-1024-16-false | 30 | 0.300473333 | 0.283720000 | -5.58% |
| plan-1024-32-false | 30 | 0.309463333 | 0.294436667 | -4.86% |
| plan-1024-16-true | 30 | 0.211596667 | 0.211986667 | +0.18% |

Raw samples, exact inputs with SHA-256, artifact hashes and runnable benchmark/regression drivers are retained in the workspace round `优化验证-20261208-101521`. Reproduce from that directory with `node measure.mjs MoonTestShard` and `node regression.mjs MoonTestShard`; the baseline and candidate release CLIs must be built first.

## Package preflight

The code archive contains 52 files; SHA-256 `11b010408fdefdf90ec42bbc48ffab40f52004da72e2c6d91d069c1836108e6d`. Every file matched its Git code commit after newline normalization. The archive was preserved outside the checkout before adding this record. Later documentation commits produce a different release archive hash.

The configured DeepSeek helper was unavailable. No helper suggestions or tests are claimed for this round.
