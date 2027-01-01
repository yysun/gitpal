# Live repositories
Superseded in part: [graph-deck](req-graph-deck.md) replaces the last 100 commits of HEAD, and [source-control](req-source-control.md) adds staging and committing.

The 3D viewer uses samples despite launching inside a repository. Replace simulated production data and actions from 3d-navigation. Update README.md. No indexed living docs.

- [x] Launch shows the real root, branch or detached/unborn state, recent searchable commits, local files and working status.
- [x] Read local text and inspect a selected commit's changed paths and patches, including initial commits. Handle absent or binary content clearly.
- [x] Pick another worktree in the window or refresh. Success resets stale selection, history and search. Cancellation or failure preserves the current view.
- [x] Preserve read-only Git isolation, navigation and per-launch-root focus. No repository helpers or opening files through links outside the worktree.
- [ ] Support Windows x64 and native macOS Intel/Apple Silicon through the same packaged launcher, directory picker and platform search shortcut. Confirm native Mac operation when a host is available.

Manual refresh, last 100 commits, first-parent comparisons for merges. No Git writes, remote services, live watcher or persistent favorites. No open design questions.

Local discovery
- [x] List repositories visited in this window and discover local worktrees under a chosen folder without scanning unrelated locations. Include linked trees, avoid following directory links and handle partial results.
- [x] Outside a worktree, start in the chooser with direct open and discovery. Do not initialize Git or conceal missing Git. Supersedes the non-repository launch rejection in npx-godot-distribution.
