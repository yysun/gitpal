# Center views

Base d45433f. Implements [the requirements](../../../../reqs/2026/12/31/req-center-views.md). No migrations, dependencies or one-way changes. Low risk: reversible, in-memory and local to three files.

## Decisions

- **One panel, two views.** History and File stay in panel 1, which already keeps its editor mounted behind the graph. `orbit.gd` and its three positions do not change.
- **State.** `data.content` holds what is open (path, kind, full commit id, its short name, and the list it came from) and `data.reading` says whether it shows. `mode` and `file` are computed from them. Selecting a commit only clears `reading`.
- **Opening is atomic.** A request holds the wanted content, and its result replaces content and text together. So an old diff never appears under a new name. Diff reads use the stored commit id, never a row or the selected commit. Reads for files and diffs show "Reading…" only after 300 ms.
- **Back.** One number replaces the stack: the list to return to at full width.
- **Lists.** A commit's list is copied on opening, as it cannot change. The working tree's is read from the latest status. The last list that held the open file is kept, and its order finds the closest earlier file still listed. The neighbors follow from there in the current list.
- **Same content.** Opening what is already open keeps its position but always replaces its origin: the list for previous and next, and the one for Back. The comparison includes the commit. An open diff is not read again unless its read failed. A local file is, because writes can outrun the watcher.
- **Text.** The editor is updated while hidden, so refresh can restore its position. Carriage returns are dropped on arrival, because TextEdit drops them and the texts would never compare equal.

- **Text and Diff.** Added by the user after phase 2. Both reads go through the guarded reader. `diff.autoRefreshIndex` is off, because `git diff` otherwise rewrites the index in spite of `GIT_OPTIONAL_LOCKS=0`. A file that HEAD lacks is shown as all additions, built from its text.

## Phased Tasks

### 1. History and File share the center
- [x] `app/sample.gd`: content, reading, computed mode and file, atomic request and receive.
- [x] `app/workspace.gd`: keys and buttons 1–4, showing either view, Back, quiet reads, refresh of a hidden file.
- [x] `app/panel.gd`: titles, numbers, commit in the File header, highlight rules.

### 2. Previous and next
- [x] `app/sample.gd`, `app/workspace.gd`, `app/panel.gd`: list, position, `[` and `]`, header buttons, Changes kept in step.

### 3. Text and Diff
- [x] `bin/repo.mjs`, `bin/reader.mjs`: working tree diff, file at a commit, refresh of either side. `test/repository.test.mjs`: staged with unstaged, new, deleted, binary, large, unborn, index unchanged, filters and textconv not run.
- [x] `app/`: switch in the header and on `D`, places per side, colors only in a diff. Checks in `test/navigation.gd` and `test/live.gd`.

### 4. Checks and docs
- [x] `test/navigation.gd`: keys from overview, focus, full width and a swapped order, with and without an open file. Scroll and selection kept. Back after several steps. Ends of the list, rapid header clicks, keys during a drag. Narrow header fits. Replace the checks of the old stack with the new Back.
- [x] `test/live.gd`: step through a commit after selecting another, same path in two commits, a new commit arriving before that step, hidden local file edited with CRLF endings and its scroll and selection kept, the open file and an earlier one leaving the working tree list together, the same local file opened from Files and then Changes and the reverse, failed read tried again, old content whole during a read, worktree switch closes the file.
- [x] README.md: panels, keys, Back, previous and next.
- [x] Screenshots of both views at 1440 × 900 and 560 × 360.

## Risks

Input is ignored during a read, so a very fast second press of `]` can be lost. Ten diff reads here took 36–42 ms, so presses are not queued. Windows was not measured.

Milestones 9dd89a7, a2ee452, 7a83a32 and 9d57ef5, all verified.
