# Active repository refresh

Mac execution and performance verification remain open. Both Mac builds were cross-compiled on Windows.

## Summary

Milestone 8706142 replaces the resident Node watcher with C helpers using Windows directory notifications or macOS FSEvents. GitPal still uses Node for launching and short-lived Git reads. Milestone 2b6490d checks for unexpected idle reads after checkout activity settles.

## Verification

AR risk: non-low — native process lifecycle, cross-platform packaging and resource use.
AR review round: 3; reviewer: reused
AR passed: no blocking architecture flaws

CR risk: non-low — asynchronous retry and notification timing.
CR review round: 4; reviewer: reused
CR passed: no major findings

VR risk: non-low — native watcher behavior and resource use across platforms.
VR review round: 2; reviewer: reused

- Criteria 1–3 complete on Windows. All 10 tests passed, including live Git, view preservation, recovery and repository switching.
- Criterion 4 complete for build and packaging. All three C binaries shipped with only OS library imports. Windows packaged startup and EOF passed.
- Criteria 5–6 incomplete across platforms. Windows passed linked metadata, coalescing, suspension and backup checks. Idle working set fell from 51.86 to 4.35 MiB. Sustained-write CPU fell from 77.04% to 1.33% of one core at differing write counts. Both emitted two signals.
- CR passed round 4. Phase 2 tasks 3–4 remain open. Run the installed helper, Godot fixture and benchmark on Intel and Apple Silicon Macs to verify delivery, shutdown and overhead.

VR incomplete: native macOS scenarios 5–6 and CPU and working-set measurements remain unverified.

## Notes

Windows x64, Node 26.15.1, Godot 4.8 stable. The installed npm tarball contained all three builds, byte-for-byte. The Windows helper acknowledged readiness and exited on pipe closure.

The benchmark sampled only the watcher PID on normal Windows temporary storage. The baseline used b72a5c1 with the same writer and sampler. Memory is the working set at the end of each phase. Both idle samples measured zero CPU ticks. The [Godot idle resources report](godot-idle-resources.md) covers the whole app, including Git refreshes.

| Helper | Phase | Seconds | Writes | MiB | CPU ms | One core |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Node | Idle | 10.23 | 0 | 51.86 | 0 | 0% |
| C | Idle | 10.26 | 0 | 4.35 | 0 | 0% |
| Node | Active | 18.74 | 26,000 | 52.60 | 14,437.5 | 77.04% |
| C | Active | 18.73 | 23,850 | 4.34 | 250 | 1.33% |

The stress loop writes in batches of 50 for 17 seconds, then allows notifications to settle. Results describe this workload. An additional sandbox run measured 4.38 MiB idle and 0.66% of one core during 25,050 writes for C.

On each Mac architecture, follow [scenarios 5 and 6](../../../tests/test-active-repo-refresh.md). Install the packed archive, verify execution and pipe closure, run `npm test` with `GITPAL_TEST_ENGINE` set after Godot import, then run `node native/benchmark.mjs` from the checkout. Record results before closing the remaining criteria.
