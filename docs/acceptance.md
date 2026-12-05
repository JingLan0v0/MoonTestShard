# Verification evidence

## Mooncakes 0.1.2 publication on 2026-12-05

The release source was `ebd9be790db10f053d03c9d7b519aa8a88e7214d`. Its [GitHub Actions run](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47507518677)
passed on Windows and Ubuntu. All 27 files in the local archive matched
the Git source. The full verification passed after clean extraction.

The 4 CLI fixtures and 40 seeded manifests produced identical results. Local medians for 35 plans with 32 workers, 1024 jobs and 16 labels per job were 746.4 ms before and 223.5 ms after.

The [public Mooncakes version](https://mooncakes.io/docs/JingLan0v0/testshard@0.1.2) and [download](https://download.mooncakes.io/user/JingLan0v0/testshard/0.1.2.zip)
matched the publisher archive and registry SHA-256 `27d8729fc491fcc2dbea0569872b9b64d9a7d8aaa3aa076f9b77bec78cdb5771`.
Registry publication timestamp: 2026-12-05T10:06:00.064452+00:00.
A fresh anonymous install passed in Debug and Release and matched every ZIP file.
The installed consumer assigned a co-located group to the worker at bit 31 with the same availability bounds.

## Mooncakes 0.1.1 publication on 2026-12-05

The release source was `617869ce64e37fbb61f864bfe3fd484818ee435e`. Its [GitHub Actions run](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47506941949)
passed on Windows and Ubuntu. All 27 files in the local archive matched
the Git source. The full verification passed after clean extraction.

The constrained fixture improved from 17 ms to 15 ms estimated makespan and met its 16 ms budget. An independent check of 32 generated manifests found no increases in estimated makespan and replayed worker eligibility and group placement.

The [public Mooncakes version](https://mooncakes.io/docs/JingLan0v0/testshard@0.1.1) and [download](https://download.mooncakes.io/user/JingLan0v0/testshard/0.1.1.zip)
matched the publisher archive and registry SHA-256 `e5bda3271e511d72ebd4e24e97cac828d778e8ff5b7e6eb6fc65e5540dcf0841`.
Registry publication timestamp: 2026-12-05T09:59:13.753291+00:00.
A fresh anonymous install passed in Debug and Release and matched every ZIP file.
The installed consumer reproduced the 15 ms assignment and budget pass.

## Mooncakes 0.1.0 publication on 2026-12-05

The release source was `2f0f0ec2b8c2a3e87b52fe9d0644cd38fcf60572`. Its [GitHub Actions run](https://github.com/JingLan0v0/MoonTestShard/actions/runs/47473270277)
passed on Windows and Ubuntu. All 27 files of the local module
archive matched the tracked files in the source commit, and the full Debug
and Release verification passed after clean extraction.

The [public Mooncakes version](https://mooncakes.io/docs/JingLan0v0/testshard@0.1.0) and [download](https://download.mooncakes.io/user/JingLan0v0/testshard/0.1.0.zip)
were verified after publication. The public ZIP matched the publisher archive
and registry SHA-256 `1b49f0928e7adc7a40346defb91093e4d00848a39d3b1e7e48f054147bfc379d`.
Registry publication timestamp: 2026-12-05T09:47:55.905767+00:00.

Two standalone build modes passed after installing `JingLan0v0/testshard@0.1.0`
in a fresh anonymous tool home. All installed files matched the public ZIP.
The consumer verified co-location on a compatible GPU worker, default timing and a budget shortfall.

## Local MVP verification on 2026-12-04

On 2026-12-04, the pinned toolchain verified code commit e607b5c6b1278d5d51d4e35001bb6160779ebde4 in
Debug and Release. All 2 MoonBit tests passed in each mode.

All four command examples ran in each mode. Twelve seeded workloads were checked independently for partition integrity, eligibility, group placement and time accounting. Three reversed manifests produced identical plans.

The local module archive contained 25 files matching the Git blobs
for this commit. A full second verification passed after clean extraction.
