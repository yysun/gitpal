# Godot idle resources

## Summary

28a55eb enables on-demand drawing and restores normal scheduling during input and camera travel. GitPal uses the dummy audio driver, three engine workers and smaller OpenGL batches. The watcher and its timing are unchanged.

## Verification

AR risk: non-low — engine-wide rendering and resource changes can affect input latency and automatic refresh.
AR review round: 1; reviewer: new
AR passed: no blocking architecture flaws

CR risk: non-low — engine-wide rendering and worker settings affect idle wake-up and active interaction.
CR review round: 1; reviewer: reused
CR passed: no major findings

VR risk: non-low — engine scheduling and rendering changes affect input and refresh behavior.
VR review round: 1; reviewer: reused

1. Complete. Matched idle Godot CPU fell from 6.56% to 1.95% of one core and mean working set from 232.30 to 227.71 MiB. Alternating checks confirmed the direction. The earlier 209.97 MiB baseline shows that absolute memory use varied.
2. Complete. All 10 tests and 2,573 navigation checks passed. Median first moving frame improved from 14.97 to 0.98 ms. Travel increased by 10 ms, within one display frame. A real file addition visibly refreshed the panel and window without input.
3. Complete. Four-phase job samples report process activity, CPU, working set and measurement limits. Continuous writes differed between runs, 16,480 versus 18,000, with 34 child processes in both.

All AP tasks complete. CR passed round 1.

VR passed: all acceptance criteria complete

## Notes

Windows x64, 20 logical processors, 60 Hz, Godot 4.8, Node 26.15.1. Full job measurements include short-lived readers, Git and console hosts. The final comparison ran optimized first and base second on a 2,000-file fixture. Each cell gives base then optimized.

| Phase | Machine CPU | Mean MiB | Sampled peak MiB |
| --- | --- | --- | --- |
| Idle | 0.328% → 0.098% | 243.82 → 239.24 | 243.91 → 239.26 |
| Spaced edits | 1.024% → 0.689% | 262.16 → 248.68 | 334.68 → 327.70 |
| Continuous | 1.131% → 0.301% | 256.55 → 243.42 | 336.99 → 327.61 |
| Settled | 0.289% → 0.078% | 251.68 → 241.07 | 251.68 → 241.07 |

Two extra 10-second samples per version in alternating order averaged 233.71 → 226.05 MiB for Godot. Working set includes shared pages. Individual peaks can fall between samples. The first settings-only trial increased measured RAM against the earlier cold baseline. Expect modest memory savings with run-to-run variance.

Run Godot with `--path app --script ../test/idle.gd` after import. Timing begins at synthetic input injection and ends at post-draw, excluding physical input and monitor delay. A static second required zero draws. macOS and high-refresh hardware were not measured.
