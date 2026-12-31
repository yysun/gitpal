# npx-godot-distribution

Base 80a7dbc52303bdcfc1ba8622242268339aaf83c9. New project, no migration or breaking removal. Revert launcher to roll back. No existing living docs. Use the requested GodotPal dependency for shared installation and private imports. No PeekPal edits or publication. Remote tags, both Mac architectures and a cooperating PeekPal build are external verification dependencies.

## Phased Tasks

### 1. Resolve the verified runtime
- [ ] Pin github:yysun/godotpal#1.0.0 (531f159, requested release replacing HEAD, package metadata only) in a private Node 22+ single-bin manifest. Probe npm installation and GodotPal prepare with a temporary minimal project on Windows. Require a verified executable and imported copy before building the viewer.

### 2. Open the caller's worktree
- [ ] Resolve absolute trusted Git outside caller-controlled search paths, disable optional locks and external helpers, inspect canonical root, branch, recent history and status before provisioning. Keep untrusted text out of commands and executable paths.
- [ ] Serialize startup per physical root via OS-owned launcher lock. Use private per-session files for viewer readiness after first frame and focus acknowledgement. Reject early exit, timeout and unresponsive live windows. Recover dead records and report version conflicts.
- [ ] Package a read-only Godot snapshot viewer with selectable history/status and version. Document commands, support, isolation and targeted recovery in README.
- [ ] Add focused Node tests and run npm test for discovery, isolation, failure and ownership.

### 3. Verify distribution
- [ ] Exercise packaged Windows launches, focus, recovery and engine/import reuse per E2E spec.
- [ ] Verify real tags on all platforms, runtime failure matrix and coordinated PeekPal scenarios per E2E spec. Keep unavailable evidence open.

Milestones 356ccbb (initial dependency, Windows headless probe passed) and 933154c (viewer, nested fixture and native title checked). CR found protected PID reuse can block relaunch. Handle uncertain liveness via focus acknowledgement and heartbeat.
