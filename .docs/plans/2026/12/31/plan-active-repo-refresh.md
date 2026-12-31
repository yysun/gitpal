# Active repository refresh

Base eef0fad6ba7a37651cd14c66897c665a19b58b89. Clean entry. No dependencies, migrations or one-way changes.

## Phased Tasks

### 1. Follow the live worktree in place

- [x] Probe Godot 4.8 headless nonblocking child pipes for prompt reads and EOF on closure. Require a successful signal and child exit before integrating.
- [x] Use a viewer-owned Node fs.watch helper with nonblocking pipe signals, coalescing and periodic backup checks to avoid frequent full Git scans while idle. Cover worktree and external Git directories and close on switch or viewer exit. In workspace.gd use one independent background thread with a delay between inspections, reuse the guarded reader for snapshot and open local preview. Reject changed roots and obsolete results after foreground reads, defer during dialogs and gestures, join on exit and retry failed inspections. Avoid redraw on unchanged data.
- [x] Merge into the model without reset. Anchor scrolled lists by path or OID, preserve editor position and valid selection, keep selected OID even outside recent history. Document polling and manual behavior in README.md.
- [x] Extend real Git headless coverage in test/live.gd and run npm test with GITPAL_TEST_ENGINE including the story scenarios.

Milestone 1e2af8a. Godot 4.8 pipe probe received signal at 53 ms and observed child exit. Focused linked watcher and headless live scenarios passed on Windows.
