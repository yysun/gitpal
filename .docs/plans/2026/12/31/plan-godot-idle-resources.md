# Godot idle resources

Base 2b6490dece7d0ae18961a2012efc9967a2b6260f. Preserve existing uncommitted active-repo-refresh records. No migrations or dependencies.

## Phased Tasks

### 1. Establish the cost and responsiveness baseline
- [x] Confirm the prior Windows job sampler captures a rendered 1000×650 window, process tree and watcher. Rerun unmodified on the base checkout and retain samples. Stop if the job or window is missing.
- [x] Use a repeatable rendered Godot input probe before and after. Measure idle loop gaps, synthetic key to first changed frame, and 200 ms camera travel. Compare timing distributions and motion frame counts. Investigate a delay exceeding one display frame or visible stutter.

### 2. Reduce idle engine work
- [x] Probe supported Godot 4.8 settings for on-change rendering and resource use by unused subsystems or buffers. Choose the smallest measured improvements in app/project.godot or workspace code. Keep full active rendering as needed, redraw changed panels and preserve native editor input. Avoid reducing visual fidelity.
- [x] Run npm test with GITPAL_TEST_ENGINE and rendered test/navigation.gd. Exercise idle wake, automatic refresh, and all benchmark phases. Compare CPU, mean and peak sampled working set, child activity and branch changes. Record any variance and limits.

Milestone 28a55eb. Low Processor Mode idles between updates. Input restores normal scheduling through motion. The dummy audio driver, three engine workers and 2,048-item OpenGL batches reduced measured static allocations and threads. Physics changes did not show a useful gain. No physics or asset changes shipped.

The original job sampler ran against the base checkout, an intermediate settings-only trial, the optimized build and a clean copy of 2b6490d in reverse order. All windows were unminimized and identified by title. The earlier baseline working set differed substantially, prompting additional alternating idle samples. Windows x64 Node 26.15.1 and Godot 4.8 passed 10 tests, 2,573 rendered navigation checks and 16 timed focus changes. An unattended file addition changed the Files panel texture and window pixels in one draw.
