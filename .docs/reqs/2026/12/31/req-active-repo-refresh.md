# Active repository refresh

The launch snapshot goes stale while people edit or run Git elsewhere. Keep the active workspace current automatically.

- [x] External file additions, edits, deletions, staging, commits and branch changes reach the live workspace without manual refresh, including repeated edits to an open file.
- [x] Keep framing, panel focus, expanded folders, scroll positions where possible, Back history and the selected commit and patch by identity. Show missing files in place and recover on recreation.
- [x] Stay nonmodal, tolerate temporary failures and resume after interactions. Switching repositories prevents stale reads from replacing new data. Leave demo and startup chooser idle.

Retain read-only Git and preview safeguards, manual reset and switch behavior. No source reload changes, remote fetching or instant event delivery. README.md changes. No superseded records, other living docs or blocking questions.

## Native watcher revision

- [x] Replace the resident Node watcher with bundled C executables for Windows x64 and macOS x64/arm64. No additional runtime dependencies, compiler at install time or Node watcher fallback.
- [ ] Retain linked metadata coverage, burst coalescing, sustained write limits, minimized suspension and backup recovery. Keep Git inspections in the existing short-lived reader.
- [ ] Measure watcher working set and CPU under idle and active writes on Windows and macOS, separating runtime results from build checks.

Update README.md. No changes to the development server or the Git viewer distribution model.
