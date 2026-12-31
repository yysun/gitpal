# Live repositories
Base aa8409cfe33543ccbeaf6f9adb18c52700a63e3f. No migrations or one-way changes. Window ownership stays keyed to launch root even after switching. Revert code to restore demo.

## Phased Tasks
### 1. Read-only repository data
- [x] Probe installed Godot 4.8 invoking absolute Node with JSON output. Require successful round trip before integration.
- [x] Extend bin/repo.mjs and launcher snapshot with structured Git data and absolute trusted executables. Use a packaged Node helper with bounded reads, literal paths, no external diffs/textconv and validated commit IDs. Test real temporary repos and unsafe inputs.
### 2. Workspace
- [ ] Wire app workspace and panels to snapshot, native-capable folder picker, manual refresh, search, local content and commit detail. Serialize background requests and apply successful switches atomically. Keep simulation for navigation tests only. Update README.
- [ ] Run npm test and Godot navigation checks on Windows.
- [ ] Exercise .docs/tests/test-live-repositories.md with real repos.
- [ ] Confirm macOS launch, picker and Cmd+K on a Mac (unavailable on Windows).

### 3. Local discovery
- [ ] User asked about finding local repos. Add in-memory recent roots and explicit bounded folder scan to switcher via same worker. Skip metadata, dependencies, links and inaccessible folders. Mark partial results. Validate chosen candidate via normal switch. Test discovery and recent selection, update README. No persisted history.
