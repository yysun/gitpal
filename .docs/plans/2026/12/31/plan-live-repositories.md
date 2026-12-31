# Live repositories
Base aa8409cfe33543ccbeaf6f9adb18c52700a63e3f. No migrations or one-way changes. Window ownership stays keyed to launch root even after switching. Revert code to restore demo.

## Phased Tasks
### 1. Read-only repository data
- [x] Probe installed Godot 4.8 invoking absolute Node with JSON output. Require successful round trip before integration.
- [x] Extend bin/repo.mjs and launcher snapshot with structured Git data and absolute trusted executables. Use a packaged Node helper with bounded reads, literal paths, no external diffs/textconv and validated commit IDs. Test real temporary repos and unsafe inputs.
### 2. Workspace
- [x] Wire app workspace and panels to snapshot, native-capable folder picker, manual refresh, search, local content and commit detail. Serialize background requests and apply successful switches atomically. Keep simulation for navigation tests only. Update README.
- [x] Run npm test and Godot navigation checks on Windows.
- [ ] Exercise .docs/tests/test-live-repositories.md with real repos.
- [ ] Confirm macOS launch, picker and Cmd+K on a Mac (unavailable on Windows).

### 3. Local discovery
- [x] User asked about finding local repos. Add in-memory recent roots and explicit bounded folder scan to switcher via same worker. Skip metadata, dependencies, links and inaccessible folders. Mark partial results. Validate chosen candidate via normal switch. Test discovery and recent selection, update README. No persisted history.

### 4. Launch outside Git
- [x] User raised non-repo startup. Before workspace integration, adapt launcher to return an empty chooser snapshot for Git's non-repository diagnostic only. Keep inspect rejection and other failures. Key chooser window to launch directory. Exercise chooser startup and recovery through scan or direct selection.

Milestone f0dade5 passed focused Node repository tests. Godot 4.8 probe returned JSON [42].
Milestone 04702a0 passed navigation. Milestone a1c1c1d passed npm test with GITPAL_TEST_ENGINE (9 tests) and rendered navigation (2573). Windows ET 1, 2, 4, 5 passed with injected picker cancellation and real Git. ET 3 pending on macOS.
