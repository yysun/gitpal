# Center views

Story `center-views` · 2026-12-31 · Requirements

> Key 4 is gone. The second and third criteria below, on keys, are superseded by [commit-panel](../../../../done/2026/12/31/commit-panel.md): 2 faces the center, and pressed again switches between History and File.

## Problem and outcome

Someone reviewing what an agent changed opens a diff, and the history they came from is gone. Returning to it closes the diff and loses their place. Reading a commit's files one after another needs a trip to the Changes list for each.

The center becomes a place that shows one view at a time: History (the graph) or File (the open file or diff). Files and Changes stay where they are. The user chose hiding over moving History to a side or stacking it, and asked for previous and next, on 2026-12-31.

## Acceptance criteria

- [x] History is in the center at launch and after switching repository or worktree, with no file open. Only one of History and File shows at a time, and its header names it and its number.
- [x] `1`, `2`, `3` and `4`, and matching header buttons, stand for Files, History, Changes and File. `4` does nothing while no file is open, and its button shows that.
- [x] When History or File is hidden, its key puts it in the center. The overview stays an overview, and full width stays full width. When another panel is faced, the center is faced instead, so the view asked for is always in sight. At full width, the center counts as hidden while another panel fills the window. When it already shows, its key faces it, as the number keys do today. If another panel was put in the middle, changing the view brings this one back there, as opening a file does. Switching worktree by tab changes only the view.
- [x] Going to History and back keeps the file's scroll position and text selection, and the graph's scroll position and selected commit.
- [x] Selecting a commit, in the graph, through search or with Jump to HEAD, updates Changes and keeps the open file available. File's header names the commit a diff belongs to, or the working tree. A hidden local file still follows edits on disk and keeps its position, whatever its line endings.
- [x] Back goes from File to History in one step, however many files were read. At full width it still retraces list by list: diff, Changes, History, or file, Files.
- [x] A file opened from Changes shows its position, such as "2 of 7", with previous and next, also on `[` and `]`. They walk the Changes list it came from, even after another commit is selected, and stop at both ends. Changes highlights the file and keeps it in view while it lists the same commit. Files opened from Files or search have neither. The place a file was last opened from decides, even if it was already open.
- [x] While the next file is read, the previous one stays whole, header included. Nothing flashes unless the read is slow.
- [x] If the working tree changes while stepping, previous and next use the current list. When the open file has left it, its place is after the closest earlier file still listed, so files that stay or appear later are not skipped. There is then no count, and a direction with nothing left is disabled.
- [x] File switches between Text and Diff, in its header and with `Space` (`D` until W A S D took it for movement). Files opened from Changes start as a diff, others as text. Text is the file as it was at the commit, or the local file. Diff of a local file shows staged and unstaged edits together and follows them, and an unchanged file has none. Each side keeps its place while the file stays open, and steps keep the side.
- [x] Reading never writes to the repository, its index included, or runs anything it configures.
- [x] Existing navigation stays as it is, including dragging, full width, refresh and zero idle redraws.

## Constraints and scope

Read-only. No new dependency, setting or saved state. One center position, not a docking system.

The user added the Text and Diff switch during the work, on 2026-12-31. It needs two new reads: the working tree diff and a file at a commit.

Not included: stacked panels, and back and forward through everything opened.

**Intended change.** Back used to return to the previously opened file or diff. It now goes to History, as agreed. This replaces the stack of opened files.

Supersedes "Back returns step by step" between opened files in [full-width-mode](../../../../done/2026/12/31/full-width-mode.md), and the Viewer name in [3d-navigation](req-3d-navigation.md). Changes README.md.

No blocking questions.
