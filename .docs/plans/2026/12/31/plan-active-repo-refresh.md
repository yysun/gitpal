# Active repository refresh

Base eef0fad6ba7a37651cd14c66897c665a19b58b89. Clean entry. No dependencies, migrations or one-way changes.

## Phased Tasks

### 1. Follow the live worktree in place

- [x] Probe Godot 4.8 headless nonblocking child pipes for prompt reads and EOF on closure. Require a successful signal and child exit before integrating.
- [x] Original implementation at 1e2af8a used a viewer-owned Node fs.watch helper with nonblocking pipe signals, coalescing and periodic backup checks to avoid frequent full Git scans while idle. Cover worktree and external Git directories and close on switch or viewer exit. In workspace.gd use one independent background thread with a delay between inspections, reuse the guarded reader for snapshot and open local preview. Reject changed roots and obsolete results after foreground reads, defer during dialogs and gestures, join on exit and retry failed inspections. Avoid redraw on unchanged data.
- [x] Merge into the model without reset. Anchor scrolled lists by path or OID, preserve editor position and valid selection, keep selected OID even outside recent history. Document polling and manual behavior in README.md.
- [x] Extend real Git headless coverage in test/live.gd and run npm test with GITPAL_TEST_ENGINE including the story scenarios.

Milestone 1e2af8a. Godot 4.8 pipe probe received signal at 53 ms and observed child exit. Focused linked watcher and headless live scenarios passed on Windows.

### 2. Replace the resident helper and measure overhead

The !! revision starts from b72a5c1 including subsequent tuning. The Node runtime dominates memory. Preserve phase 1 outcomes, replacing its watcher implementation. No new end-user prerequisites.

- [x] Probe a verified build-only Zig compiler for minimal Windows and both Mac targets, including system API linkage and arm64 signing. Require buildable targets before integration. A Windows build cannot prove Mac runtime behavior.
- [x] Build and bundle C helpers using ReadDirectoryChangesW and FSEvents. Preserve noise filtering, 650 ms quiet period, 15 s deadline, readiness, failure recovery and exit on stdin closure. Keep the platform-specific executable path under package control and pass resolved watch roots from the Git reader. Remove the resident Node path. Document build and runtime behavior.
- [ ] Exercise the bundled helper with real Git, Unicode paths, linked metadata, bursts, continuous activity, shutdown and viewer interactions. Check npm contents and executable modes. Run npm test with Godot where available.
- [ ] Provide and run an idle and active benchmark isolating child CPU time, elapsed time, memory and notification counts. Record OS and architecture, runtime gaps and comparison with the previous Windows watcher.

Milestone 8706142. Zig 0.14.1 compiled all targets. The ARM binary contains an ad hoc signature and all import tables use OS libraries. Git tracks both Mac binaries as executable. Windows npm packing drops mode bits, so the Mac launcher restores execute permission when needed. Installed tarball contained all three and the Windows helper signaled readiness and exited on EOF. Focused Windows live and linked tests passed. Mac execution and resource measurements pending.

Milestone 2b6490d. A checkout retry could precede its trailing notification. The idle check now waits for the cooldown and checks every frame. Windows tests and benchmark passed. The last two tasks remain open for native Mac evidence.
