# MoonTestShard 0.1.85

Published on 2027-01-02. Cache single and paired worker requirements separately for jobs with the same eligibility mask. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/53311395105) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.84

Published on 2027-01-02. Collect estimated jobs in one pass and count missing durations during uniform plan validation. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/53286121273) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.83

Published on 2026-12-30. Assign ordered groups with equal total durations without materializing intermediate batches. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/52771985937) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.82

Published on 2026-12-27. Reduce planning overhead while retaining indexed label lookup for large sets. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/52118185633) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.81

Published on 2026-12-26. Reuse validation for alternating long job requirement sequences within a plan call. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51968150583) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.80

Published on 2026-12-26. Avoid repeated validation of identical long worker label sequences within a single plan call. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51965154057) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.79

Published on 2026-12-26. Recognize rotated strictly increasing job IDs during validation and restore order without a full sort. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51962166494) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.78

Published on 2026-12-26. Reuse equal worker label intersections during uniform scheduling. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51957358578) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.77

Published on 2026-12-26. Bound worker scans for mixed requirements, rotate equal unrestricted batches and skip sorting placements already in priority order. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51951975149) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.76

Published on 2026-12-26. Schedule equal-duration ungrouped jobs directly when varying requirements select the same eligible workers. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51932465451) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.75

Published on 2026-12-26. Use direct round-robin scheduling for ungrouped jobs with equal estimates and varied requirements met by every worker. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51901849437) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.74

Published on 2026-12-26. Write compact CLI reports directly from the plan, preserving JSON escaping and byte order. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51813610394) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.73

Published on 2026-12-24. Skip redundant high-byte radix passes during stable placement sorting. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/51561024270) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.72

Published on 2026-12-22. Streamline request field collection and name validation while retaining unknown-field precedence and exact timing validation order. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/50988149534) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.71

Published on 2026-12-20. Sort large placement lists by eligible-worker count, descending duration and original order with stable radix and counting passes. Small lists retain the existing comparison sort. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/50613900868) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.70

Published on 2026-12-20. Assign equal-duration jobs with shared label requirements directly to eligible workers and reverse strictly descending job IDs without sorting. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/50517798058) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.69

Published on 2026-12-19. MoonTestShard simplifies assignments for jobs with equal durations and matching eligible workers. It reduces repeated label checks, groups jobs in first-seen order, builds label indexes on demand and reserves bounded space for dense two-worker budget searches. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/50498661278) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.68

Published on 2026-12-19. MoonTestShard streamlines request parsing, validates repeated labels within a single plan, combines identical worker labels and handles shared worker pools and forced assignments directly. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/50493890900) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.67

Published on 2026-12-19. Cache up to four multi-label worker masks within one plan call, with bounded miss fallback and preserved timing validation order. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/50437002004) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.66

Published on 2026-12-16. Placement calculation reuses up to four single-label worker masks within one call. Paired local JS Release tests on the selected four-label fixture observed a small median reduction, and the sixteen-label control retained identical output without a consistent slowdown. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/49802227305) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.65

Published on 2026-12-16. This release reduces repeated lookups and allocations in request parsing and scheduling. Three local alternating JS Release pairs on the timed-request fixture measured about 3% lower paired median read time with identical results. Other measured planning and report fixtures showed small changes within run-to-run variation. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/49756357686) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.64

Published on 2026-12-15. This release reduces allocations in request parsing and scheduling. Five local paired JS release comparisons measured about 31% lower median request-read time and 8–11% lower median planning time on the selected fixtures. Fixture outputs matched the previous release. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/49542774140) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.63

Published on 2026-12-15. Timing override parsing reserves the incoming timing map capacity before inserting entries. On the local JS release fixture with 1024 jobs and 1024 timing entries, six paired batches measured about 14% less time for reading an already decoded timed request and 8% less time for the already decoded timed request, plan and report together. Each fixture output was checked outside the timed loop. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/49457602850) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.62

Published on 2026-12-14. Request reading iterates map entries directly and collects job and worker fields in one map pass before validating them in the original order. Same-process alternating measurements of read_request plus field verification on two already decoded 1024-job fixtures found order-adjusted elapsed-time reductions of about 5% for dense input and 20% for sparse input. The comparison excludes JSON decoding, planning and rendering. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/49249063195) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.61

Published on 2026-12-14. Scheduling reuses batch estimates and hoists repeated lookups in exchange while preserving the original swap search and ordering. In five local JS Release comparisons the 1024-job fixture changed from about 1.350 to 1.300 ms per plan. This is a small, fixture-specific observation. Public plan and direct exchange regression checks preserve the chosen swap and unchanged failure path. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/49240525054) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.60

Published on 2026-12-13. Unique-name validation uses one map insertion, and placements reuses the last eligible-worker array for consecutive identical worker masks. Local 15-pair core medians changed from 388.4867 to 364.8167 microseconds for 993 jobs on 31 workers, and from 186.0 to 172.4 microseconds for the grouped workload. The A/A ratio was 1.0005. Public plan and CLI compatibility checks passed; these are input-specific measurements. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/49074628564) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.59

Published on 2026-12-12. Relocation considers a precomputed top-three eligible receiver list for each shared eligibility array, preserving the original receiver ordering under two exclusions. On 32 workers and 1024 jobs with four labels, eight paired medians changed from 0.7202 to 0.5638 ms per plan. The group-only control changed from 0.2486 to 0.2482 ms. These are local core measurements. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48970880381) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.58

Published on 2026-12-11. The existing five-to-sixteen-label validation path reserves duplicate-map capacity from the already-checked label count, avoiding growth during insertion. Zero-to-four-label fast paths, invalid-name and duplicate error priority, input ownership and scheduling are unchanged. The recorded sixteen-label planning batch median changed from about 107.79660 to 79.34540 ms; the three-label control retained its prior path. No general or CLI speedup is claimed. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48707970310) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.57

Published on 2026-12-10. Exactly three or four worker and required labels are checked directly in their original order, preserving invalid-name and duplicate error priority and messages without allocating a temporary map. Zero, one, two and five-or-more label paths retain their prior behavior. Direct public Request regressions cover eligibility, input ownership and later-call freshness. The recorded three-label core median changed from about 0.396228 to 0.207355 ms. The five-label control was about 6.17% slower in author r1 and 3.43% faster in a focused reviewer recheck, so no stable control change or general or CLI speedup is claimed. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48470599988) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.56

Published on 2026-12-10. Exactly two worker or required labels are validated directly in their original order, avoiding a temporary duplicate-detection map. Names, duplicate rejection, error messages and validation priority are unchanged, including direct public Request construction that bypasses JSON reading. Other label counts keep the original path. The recorded 1024-job/32-worker two-label core benchmark improves, while the three-label control remains within observed noise; no general or CLI speedup is claimed. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48464510720) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.55

Published on 2026-12-09. Planning checks copied job and worker IDs using the same String::compare ordering as the original sort, and skips sorting only when already ordered. Validation order, input ownership, deterministic plans and later-call data freshness remain unchanged. On the recorded ordered 1024-job/32-worker input, the five-run core median changed from 0.335677 to 0.308848 ms (about 8.0% less time). The reversed-input control changed from 0.439309 to 0.445660 ms (about 1.5% more, within observed run variation). No universal or CLI speedup is claimed. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48306808908) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.54

Published on 2026-12-09. Heterogeneous placement keeps the first eligible worker as its initial choice, skips scanning when that load is zero and stops after a strict improvement reaches zero. Nonnegative loads make further improvement impossible; existing tie order and plans are preserved. The same synthetic 32-job/32-worker input reduces selection scans from 961 to 496 and selection-load reads from 993 to 528. The measured core change is about 7.65% versus a -0.76% A/A control; the 1024-job change remains within noise. Counts came from separate instrumented copies, not product or timed code. No broad CLI speedup is claimed. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48287194515) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.53

Published on 2026-12-09. History replay now rejects hard-linked aliases of the same physical timing report before duplicate sampling. The reproduced 1/9/100 ms history has a 9 ms median; a hard link formerly counted 100 twice and changed it to 55 ms. Independent equal-content files remain accepted. The runtime uses filesystem device/inode identity, with canonical-path fallback when an inode identifier is unavailable. No scheduling-library API or placement semantics changed. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48203206290) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.52

Published on 2026-12-08. Reuse the already-proven rounded and pool lower bound to stop strict-improvement searches once an optimal plan has been reached. Placement, ordering, bound formulas, pair budgets and budget repair are unchanged. Rounding-gap examples preserve the complete plan and skip exchange, tied-worker relief and relocation searches. The original uniform 993-job control was already handled by the rank bound and has no claimed gain. Core-only gains on affected inputs do not establish an end-to-end CLI speedup. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48026158699) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.51

Published on 2026-12-08. Heterogeneous placement caches the current best worker load and skips comparing the first eligible worker with itself. Strict tie handling, eligibility and deterministic plans are unchanged. All 256 seeded baseline comparisons matched 0.1.50. On the same 1024-job/32-worker input, two 21-batch core measurements changed from 0.265685 to 0.254200 ms and from 0.273513 to 0.256931 ms per plan (about 4.3% and 6.1% faster). Actual CLI comparisons were byte-identical; small end-to-end timing differences do not establish a stable CLI speedup. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/48003845289) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.50

Published on 2026-12-08. Removed 77 ordinary explanatory comments while preserving implementation tokens, API documentation and semantic markers. Only necessary version metadata changed. One adjacent blank line left by comment removal was also deleted. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47983537218) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.49

Published on 2026-12-08. Placement preparation allocates its result array once while preserving eligibility and deterministic order. All 400 local baseline comparisons matched 0.1.47. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47974281101) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.48

Published on 2026-12-08. Placement preparation allocates its result array once while preserving eligibility and deterministic order. All 400 local baseline comparisons matched 0.1.47. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47971540176) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.47

Published on 2026-12-07. Large job sets reserve identifier-validation table capacity before planning. All 369 local baseline comparisons matched 0.1.46. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47834783091) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# 本地候选 0.1.47

2026-12-07 完成本地测量、回归和离线包预检。代码提交为 0ff889eda288b8f28c2ae6caea158ca69be5bc95。见 [本轮验证记录](local-optimization-2026-12-07.md)。远端上一发布版本为 0.1.46。

# MoonTestShard 0.1.46

Published on 2026-12-07. Scheduling ties use each batch position after sorting job identifiers once. Exact reports matched 0.1.45 on 220 tie-heavy cases, including reversed job and runner lists. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47782511970) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.45

Published on 2026-12-07. Two-runner budget discovery collects broad eligibility masks in one pass and excludes runners that belong to a broader pool. All 3,000 comparison reports and budget decisions matched 0.1.44 and the existing independent enumerator. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47778789870) ran three shards and audited four checks.
See [acceptance evidence](acceptance.md).

# MoonTestShard 0.1.44

Published on 2026-12-06. The budget planner can reuse the bounded two-runner solver for disconnected two-runner components. One Linux and Windows fixture now meets its 29,000 ms budget after previously reporting a 31,000 ms plan. Enumeration confirmed the optimum of 29,000 ms and the separate Windows shard retained its 12,000 ms load. All 3,000 generated budget decisions matched an independent exhaustive check, with 17 previously missed feasible budgets. The unchanged connected-fleet control with 16 runners and 1,024 jobs took 10.812 to 10.786 ms including JSON decoding across 25 alternating batches after 80 warmups. History replay rejects repeated paths to the same canonical report and accepts distinct files with equal content. The Windows directory alias, unchanged matrix output on errors and independent samples were verified. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47632790615) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.43

Published on 2026-12-06. A bounded repeat of successful two-hop relocations reduced the sample's makespan from 106,000 ms to 93,000 ms, meeting its 93,000 ms budget and matching the best of 64 independently enumerated assignments. The 91,000 ms lower bound, worker eligibility and co-location remained valid. Among 25,624 generated small cases, 12 improved and the remaining reports were byte-identical. The unchanged 16-runner, 1,024-job mixed-fleet Release control took 4.473 to 4.371 ms across 25 alternating batches of 50 plans after 80 warmups. The CI adapter accepts UTF-8 BOMs in manifests, history and receipts and rejects malformed UTF-8. Both paths were verified through the actual plan, run and audit commands. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47631503202) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.42

Published on 2026-12-06. For fully interchangeable runners the planner avoids building eligibility subset tables and uses a fixed winner tree for least-load selection on larger fleets. The local Release median for 1,024 varied jobs across 32 runners was 0.791 to 0.667 ms. The 16-runner control was 0.816 to 0.737 ms. Both reused parsed requests and used 80 warmups and 25 alternating batches of 50 plans. Exact reports matched the old release, including 17-runner, one-block indivisibility, 24 generated homogeneous and 84 mixed controls. The audit now resolves existing parent paths before accepting a missing output path. The independent Windows reproduction verified that a directory alias cannot add a report to the receipt directory. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47630405150) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.41

Published on 2026-12-06. The planner skips receiver combinations that cannot improve tied worker peaks. A local Release comparison reused one parsed request with 32 workers and 1,022 jobs. The median changed from 2.204 to 1.881 ms after 80 warmups and across 25 alternating batches of 50 plans. Assignments, bounds, peak load and default matrix matched 0.1.40. Both relocation examples and 84 generated controls matched as well. History and receipt readers now reject fractional tokens that JavaScript rounds to safe integers. The CLI verified both readers and accepted exactly integral decimal and exponent forms. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47629194173) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.40

Published on 2026-12-06. The timing-history adapter passes measured estimates separately from the original manifest. Six cases that 0.1.39 accepted during history replay are now rejected in both planning paths, including duplicate keys, escaped duplicates, decimal and exponent spellings, zero and an out-of-range duration. Default and valid-history matrices are byte-identical to 0.1.39. A measured null retains its established meaning and uses the estimate. Missing durations retain the existing estimation behavior. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47625069002) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.39

Published on 2026-12-06. The release keeps duration granularity for batches that share the same eligible runners. One generated CI example with three GPU-only batches and a 1 ms job shared with a spare CPU runner improved the lower bound from 150,000 to 180,000 ms, matching the exact optimum. The assignment stayed the same. Across 64 independently enumerated small cases, 16 bounds tightened and every assignment stayed the same. The published fixture also checked a co-located batch and a 60,001 ms pinned job. An audit retry removes the previous timing report before checks. The CI adapter also refuses to overwrite receipt inputs. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47624035808) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.38

Published on 2026-12-06. The dense subset transform now combines two runner bits per pass, with one final pass when the runner count is odd. A test compared all 6,240 table cells across four widths with direct subset sums. For 12 runners and 314 masks, the local Release planning median was 0.966 to 0.923 ms across 25 interleaved batches of 50 plans after 80 warmups. The odd-runner example, both sides of the dense threshold, 84 generated cases, wider controls, and the default CI matrix matched 0.1.37. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47623016008) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.37

Published on 2026-12-06. An indexed budget predecessor now uses one integer per sum. Local Release planning median for the raw 30-group fixture was 0.936 to 0.826 ms and for the normalized 100 ms fixture it was 1.216 to 0.897 ms. The larger sparse control was 8.834 to 8.782 ms. Each measured comparison used 20 warmups and 15 interleaved batches of 10 plans. Raw and normalized budget limits, 84 generated reports, larger fleet controls, the default CI matrix, and complete shard assignments matched 0.1.36 byte for byte. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47622134742) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.36

Published on 2026-12-06. For 30 flexible groups in 100 ms units and unequal pinned jobs, the original 3,204,242 ms budget was met by the same 3,204,241 ms plan. The normalized predecessor index cut local Release median planning time from 4.730 to 1.265 ms across 15 interleaved batches of 10 plans after 20 warmups. CLI outputs also matched 0.1.35 for both raw and normalized capacity boundaries, the tighter budget, 40 generated reports, broader fleets and the default matrix. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47621390919) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.35

Published on 2026-12-06. For a two-runner fixture with 30 flexible task groups and a 32,079 ms budget, local Release planning median changed from 3.866 to 0.999 ms across 15 interleaved batches of 10 plans after 20 warmups. The version uses an indexed predecessor table for bounded sums and retains the sparse lookup for larger sums. The scaled sparse control measured 3.803 to 3.745 ms. Full reports, pinned eligibility, co-location, earlier bounded search cases, both 65,535/65,536 search-sum boundaries, 40 generated reports, broad and sparse fleet reports, and the default CI matrix matched 0.1.34. A separate run of the scaled control was 3.664 to 3.956 ms, showing timing variation for that control. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47620609303) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.34

Published on 2026-12-06. Sparse work tables are indexed by runner count. The scan considers smaller masks and directly adds the exact mask, omitting equal-sized nonmatching masks and larger masks. For 16 runners and 1,024 wide eligibility sets, local Release planning median was 4.775 to 4.223 ms across 25 interleaved batches of 50 plans after 80 warmups. Wide, narrow, dense, 36 mixed, and 24 generated sparse reports matched 0.1.33 byte for byte, as did the rejected and feasible pinned-budget reports and the default CI matrix. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47619596923) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.33

Published on 2026-12-06. For the two-runner fixture with 28 even-duration flexible batches and one 1 ms pinned batch on each runner, each runner has odd load. The 3,367,496 ms budget is impossible, and 3,367,497 ms was verified feasible. In Release the impossible fixture's local planning median was 16.560 to 0.126 ms across 15 interleaved batches of 10 plans after 20 warmups. Exact reports matched 0.1.32 for the two budgets, the earlier recovered 21- and 28-batch cases, the 29-batch cutoff, both larger-fleet fixtures, and the default CI matrix. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47618790365) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.32

Published on 2026-12-06. For the two-runner 21-flexible-batch case, 0.1.31 exited 1 with a 1,304,781 ms schedule. This version exited 0 with a 1,303,975 ms schedule and met the stated budget. A separate bitset reachability check confirmed feasibility, and the total workload proved optimality. Runner eligibility, co-location and task coverage were checked. The reversed input gave the same report, the budget reduced by one millisecond stayed rejected, and the default CI matrix matched byte for byte. Exhaustive enumeration covered all 2,097,152 partitions of the 21 flexible batches. The 28-batch feasible and infeasible cases and the 29-batch fallback cutoff were checked. In a local Release run, the recovered fixture took 7.452 to 8.112 ms per plan across 15 interleaved batches of 10 plans after 20 warmups. The 28-batch infeasible case took 9.320 to 15.134 ms. The broad and sparse fleet report comparisons were also exact. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47618013469) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.31

Published on 2026-12-06. In a local Release comparison against 0.1.30 on 32 runners and 1,024 distinct eligibility masks of one to three runners, planner-only median was 7.304 to 5.873 ms after 80 warmups and 25 interleaved batches of 50 plans. The 16-runner broad-mask comparison was 5.135 to 4.999 ms under the same protocol. The sparse, dense, broad-pool, 36 generated mixed-pool, and 24 generated sparse reports matched byte for byte, as did the default CI matrix. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47616808849) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.30

Published on 2026-12-06. For a local Release comparison against 0.1.29 with 32 runners, 16 independent eligibility pools, and 1,024 jobs, planner-only median was 0.416 to 0.389 ms after 80 warmups and 25 interleaved batches of 50 plans, excluding parsing and process startup. Both versions produced byte-identical reports for the disjoint-pool and distinct-eligibility fixtures, 36 generated mixed cases, and the default matrix. Reversing input order also preserved the tested reports. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47615734579) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.29

Published on 2026-12-06. The constrained GPU pool example has a one-millisecond CPU-only batch, making its global duration granularity one millisecond. Rounding the pool's own bound still strengthened the result from 150 to 180 seconds, proving the 150-second budget infeasible. An independent enumeration found a 180-second optimum. The larger unrelated CPU load and the spare-eligible batch were checked separately. Exhaustive checks across 64 generated manifests found 25 tighter bounds with no changed assignments. The default CI matrix was byte-identical to 0.1.28. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47614987506) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.28

Published on 2026-12-06. In the co-located integration example, the whole-batch duration granularity increased the lower bound from 150 to 180 seconds, proving that the 150-second budget was infeasible. An independent enumeration also found a 180-second optimum. The assignments and makespan matched 0.1.27, and the default CI matrix was byte-identical. Independent exhaustive checks covered 64 additional inputs with 21 tighter lower bounds, all sound and with matching assignments. The 1,024-job maximum total passed. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47614125720) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.27

Published on 2026-12-06. Against 0.1.26 on a local Release run for 1,024 jobs and 32 workers, planner medians were 0.492 to 0.380 ms for single-label jobs and 0.535 to 0.449 ms for unlabeled jobs. Each run used 30 warmups and 21 interleaved batches of 25 plans, excluding startup and JSON handling. All tested reports and matrices matched byte for byte, including reversed inputs. Direct planner results for ten valid, boundary, and invalid label inputs matched the previous version. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47613231247) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.26

Published on 2026-12-06. Local Release planning median on a 32-runner, 1,024-job fixture with five recurring eligibility sets was 0.591 ms before and 0.527 ms after. This comparison excluded process startup and JSON parsing and used 15 interleaved batches of ten plans. The repeated-mask and distinct-mask reports, reversed inputs and default CI matrix all matched 0.1.25 byte for byte. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47612454160) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.25

Published on 2026-12-06. On the same four-runner fixture, the indivisible batches were restricted to three workers in two overlapping eligibility pools. The lower bound rose from 56 ms to 70 ms and certified that the 69 ms budget was infeasible. The schedule stayed identical, and independent enumeration confirmed 70 ms as the optimum. The default matrix remained byte-identical. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47611339469) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.24

Published on 2026-12-06. The same constrained three-runner fixture fell from a 28 ms to a 25 ms estimated finish time through a two-step move of whole task groups. It met a 25 ms budget and exhaustive enumeration confirmed that 25 ms was optimal for this fixture. Every job was assigned once with its runner requirements and co-location verified. The default CI matrix was byte-identical. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47610360745) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.23

Published on 2026-12-06. On a two-runner request with 17 movable batches, 0.1.22 returned an estimated 3,100 ms plan against the 2,907 ms budget. Version 0.1.23 found a 2,907 ms plan matching the lower bound. Every check appears exactly once, with eligibility and co-location verified. The larger fallback uses at most 65,536 subset transitions and leaves the current plan available if the cap is reached. The default CI matrix was byte-identical. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47609564946) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.22

Published on 2026-12-06. The same four-runner fixture had three indivisible 40 ms batches eligible for two GPU runners. The reported lower bound strengthened from 60 ms to 80 ms and certified the 70 ms budget was infeasible. The plan was otherwise identical to 0.1.21. Independent enumeration of all eligible assignments confirmed an optimum of 80 ms. The default CI matrix was byte-identical. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47608725852) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.21

Published on 2026-12-06. The exact same 16-runner, 1,024-task request produced byte-identical CLI output on 0.1.20 and 0.1.21, including a 934 ms bound and a 1,200 ms estimated makespan. Local Release planner medians were 8.52 ms and 5.03 ms across 15 interleaved batches of ten plans, excluding JSON parsing and Node startup. Input reversal and the default matrix were also verified. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47607304422) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.20

Published on 2026-12-06. On the same four-runner fixture, the 0.1.19 plan stalled at 21 ms. Version 0.1.20 moved one batch from each of the two tied runners to separate eligible destinations, reaching the 18 ms budget. Independent exhaustive assignment confirmed 18 ms was optimal for this fixture. Runner requirements and co-location were checked, and the default matrix matched 0.1.19. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47606477791) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.19

Published on 2026-12-06. After a successful shard, 0.1.18 left its old receipt in the shared output directory when a sequential retry failed. Reproductions covered incorrect runner labels, malformed JSON, and a failed tool subprocess. Version 0.1.19 invalidated the targeted receipt in all three cases, left the other runner's receipt intact, and published a fresh receipt after a successful retry. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47605810329) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.18

Published on 2026-12-06. A mixed shard assigned to a runner missing a required label previously ran two checks and wrote a success receipt. Version 0.1.18 validated all assignments before executing the first check. The same invalid shard ran zero checks and wrote no receipt. Both checks passed on an eligible runner, and the default CI matrix was byte-identical. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47605072035) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.17

Published on 2026-12-06. For the same two-runner request, 0.1.16 exceeded the 29 ms budget with an estimated makespan of 31 ms. Version 0.1.17 found a feasible 29 ms assignment and exited successfully. The report met the lower bound and retained worker eligibility and co-location. Comparison also confirmed the prior results for a request without a budget, a request below the bound, and the default matrix. The fallback is limited to two runners and at most 16 flexible batches. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47604500354) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.16

Published on 2026-12-06. The entire old and new plan reports were byte-identical for a dense workload with 1,023 worker eligibility masks and 10 workers, including a lower bound of 934 ms and an estimated makespan of 1,200 ms. Reversed input and the default CI matrix reproduced prior results. Local planner-only Release medians were 6.95 ms on 0.1.15 and 2.19 ms on 0.1.16 over 15 interleaved batches of 10 runs per version. Measurement excluded Node startup and JSON parsing. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47603868578) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.15

Published on 2026-12-06. In the same fixture, two runners tied at an estimated 16 ms. Relocating one batch from each reduced the planned makespan to 14 ms and met the 14 ms budget. Exhaustive assignment confirmed 14 ms was optimal for this fixture. The plan kept runner eligibility and co-location, and the default matrix reproduced 0.1.14. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47603173978) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.14

Published on 2026-12-06. The same constrained test manifest fell from a 33 ms to a 28 ms estimated makespan after refining both starting assignments. It met the 28 ms budget with the estimate lower bound of 25 ms. All checks were assigned exactly once, runner requirements and co-location held, and the default CI matrix matched 0.1.13. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47602470986) ran and audited three shards and produced the verified timing report.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonTestShard 0.1.13

Published on 2026-12-06. Both versions audited the same simulated 1,020,000 ms check and kept the original elapsed time in the receipt report. Version 0.1.12 rejected that report during replay. Version 0.1.13 replayed it with a bounded 1,000,000 ms planning estimate. With a second 200,000 ms measurement, it calculated the raw-sample median of 610,000 ms before clamping. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47549567132) ran and audited three shards and published a verified timing report for four checks.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.12

Published on 2026-12-06. The 0.1.11 CI adapter accepted a timing report that split a co-location group and accepted a receipt set that assigned a Windows-only check to Linux. On 0.1.12 both were rejected without a successful report, while valid partial timing history and the default matrix reproduced their prior results. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47548851973) ran and audited three shards and published a verified timing report for four checks.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.11

Published on 2026-12-06. The same fixture produced the same schedule on 0.1.10 and 0.1.11. The capacity lower bound rose from 36 ms to 47 ms, above the 45 ms budget. Enumerating every eligible assignment confirmed that the fastest schedule under the supplied estimates takes 47 ms. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47548142340) ran and audited three shards and published a verified timing report for four checks.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.10

Published on 2026-12-06. The same constrained manifest was run on 0.1.9 and 0.1.10. After single-group moves had stalled, the planner exchanged two whole groups. Estimated makespan improved from 30 ms to 27 ms and met the 27 ms budget. Both groups stayed together on eligible workers. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47547448290) ran and audited three shards and published a verified timing report for four checks.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.9

Published on 2026-12-06. The package reproduced the same constrained manifest on both 0.1.8 and 0.1.9. Estimated makespan improved from 24 ms to 18 ms and met the 22 ms budget. The move kept the browser checks together and assigned them to an eligible worker. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47546127261) ran and audited three shards and published a verified timing report for four checks.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.8

Published on 2026-12-06. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47544457778) ran three shards, audited four checks and published a verified timing report. An independent replay using the 0.1.6 and 0.1.7 workflow reports reproduced the rounded medians for all four estimates. Tests covered outliers, partial and reversed histories, zero durations, and invalid reports.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.7

Published on 2026-12-06. The [dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47543553022) ran three shards, audited four checks and published a verified timing report. Replaying the actual 0.1.6 workflow report from the extracted package used all four measured durations as the next plan's estimates. Local checks preserved estimates for missing rows and rejected 11 invalid history reports and 17 inconsistent receipts.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.6

Published on 2026-12-05. The [actual dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47536891400) ran three shards and published a timing report for all four checks. The downloaded report matched the original assignments and manifest estimates. Measured times cover each check callback, including subprocess startup, and exclude runner setup. The local receipt tests rejected 16 inconsistent cases.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.5

Published on 2026-12-05. The [actual dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47534833043) ran its three shards and audited all four checks against the original matrix. The local audit regression rejected nine inconsistent cases, including missing, extra, mismatched and duplicated results. GitHub recorded the three receipt artifacts: shard-linux-a, shard-linux-b, shard-windows-a.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.4

Published on 2026-12-05. The [actual dynamic-matrix workflow](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47521783517) planned and ran three shards, including a same-runner build and CLI consumer on Linux and stdin checks on Windows. GitHub recorded the three receipt artifacts: shard-linux-a, shard-linux-b, shard-windows-a.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.3

Published on 2026-12-05. The overlapping-pool example raised the proven lower bound from 45 ms to 60 ms for a 55 ms budget. The estimated plan remained 90 ms. An independent exhaustive assignment checker verified all 32 generated workloads, preserving the plans and checking the new bounds against each optimum.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.2

Published on 2026-12-05. The 4 CLI fixtures and 40 seeded manifests produced identical results. Local medians for 35 plans with 32 workers, 1024 jobs and 16 labels per job were 746.4 ms before and 223.5 ms after.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.1

Published on 2026-12-05. The constrained fixture improved from 17 ms to 15 ms estimated makespan and met its 16 ms budget. An independent check of 32 generated manifests found no increases in estimated makespan and replayed worker eligibility and group placement.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonTestShard 0.1.0

The first local MVP was verified on 2026-12-04. See the README for the build
and example commands, and [acceptance evidence](acceptance.md) for the
verified source commit and exact checks.

The [GitHub repository](https://github.com/JingLan0v0/MoonTestShard) is public. The first version was published as
[`JingLan0v0/testshard@0.1.0`](https://mooncakes.io/docs/JingLan0v0/testshard@0.1.0) on 2026-12-05. A clean anonymous exact-version install passed in
Debug and Release.
