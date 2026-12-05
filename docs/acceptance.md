# Verification evidence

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
