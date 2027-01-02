# Discard one file in Commit

Base 48c37a1, branch `claude/merged-branches-reminder-d43417`. Implements [the requirements](../../../../reqs/2027/01/01/req-discard-file.md). No migration, dependency or one-way change.

## Decisions

- **The Trash holds the copy for edited files too.** One place to recover from, one that people know, and no backup folder to clean up. Godot's `OS.move_to_trash` is native on both platforms. It runs on the main thread, where Windows has COM initialized, through a replaceable `Callable` so tests do not fill the developer's Trash.
- **Three steps through the existing write queue**, each a `discard` request to `bin/reader.mjs`:
  1. Without `seen`: check that the path is in Changes, and answer with a question and `seen`.
  2. With `seen`: compare again. For a deleted file, restore it. Otherwise answer `trash`, with no fresh snapshot, so the time until the move is short. GitPal then moves the file.
  3. With `trashed`: put the indexed version back, or drop an intent-to-add entry, and answer with a fresh snapshot.
- **Nothing gets between the steps.** Input is held from the press to the question, and from the confirmation to the last answer, as for a pull. Step 3 goes to the front of the queue and starts in the same frame as the move, so an automatic fetch or a queued press cannot overtake or drop it.
- **After the move every failure says where the edits are.** Unless the same file is still there, the app puts "the edits are in the Trash" and how to retry before any step 3 error, including a locked index, a helper that stopped and a thread that did not start. The helper leaves out "Nothing was changed" there. `execute()` in `app/workspace.gd` lists `discard` among the writes.
- **Intent-to-add** is read from the index, not the status code, which becomes ` D` once the file is gone: an index entry that `diff --cached` calls deleted, or that neither it nor HEAD has. Its entry is dropped with `update-index --force-remove -z --stdin`. Restoring it would create an empty file. Discarding one whose file is already deleted only drops the entry.
- **`seen`** is the status code, the index entry and `lstat` in nanoseconds (inode, mode, size, modified and changed times). It travels as one opaque string, because Godot would round the numbers. It needs no reading, works for links and large files, and errs toward refusing. Step 3 gets it too: if the same file is still there, the Trash did not take it, which Windows can report as success.
- **The open view.** If the pressed file's working tree version is open, as text or as any diff, its text is captured at the press and compared with the one in step 1's fresh snapshot. The stat in step 1 is taken before that read, so a later edit fails step 2. If that snapshot could not be read, refuse.
- **Restore** with `git checkout-index -u -z --stdin`, without `--force`. It never overwrites a file that exists, takes a literal path and runs smudge filters but no hook. Step 3 checks first that nothing is at the path, since older Git reports success when it skips one, and afterwards that the file is there.
- **The staged version must still be the one in `seen`.** An agent's `git add -A` can stage the deletion between the move and the restore. Step 3 then restores nothing, leaves the agent's index alone, and says that another program changed the staged version, with the object ID of the version that should have come back. A missing entry is never taken for a new file. An intent-to-add entry that is already gone counts as done.
- **Filtered files leave the list.** Git compares a file's content again when file and index were written in the same second, and GitPal reads with filters off, so a restored LFS file would stay listed. If the path is still listed after the restore, wait for the next second and run `git status` for that path with filters on. That refreshes its index entry and nothing else. It is best effort: a locked index, an error or a filter that does not round-trip leaves the file listed, but the restore has succeeded and is reported so.
- **A refusing Trash leaves the list valid.** The answer to step 2 has no snapshot, but that must not make the next commit refuse. Only ask for a refresh.
- **Parent folders** must be real folders, or missing when a deleted file's folder went too. A link there could lead outside the repository.
- **Windows** passes backslashes and refuses in step 1 if the drive has no `$Recycle.Bin` folder, because Godot suppresses the warning that Windows would otherwise show.
- **The sign** is ↺ in a column of its own before +, as in VS Code. ↶ was planned, but the system font draws it too small to read. The columns are a little narrower so that headings keep their counts.

## Phased Tasks

### 1. Helper checks and restores
- [x] Probe: `OS.move_to_trash` headless on macOS with a file and a link. The original leaves, the link's target stays. If it fails, stop and return to AR.
- [x] `bin/repo.mjs`, `bin/reader.mjs`: the `discard` action.
- [x] `test/source.test.mjs`: edited, partly staged, new, intent-to-add, deleted, staged-as-deleted then created again, type changed, odd names beside similar ones; refusals for a staged-only file, a conflict, a nested repository, a linked parent, a changed file, a changed index entry; a file created again before step 3; the same file still there in step 3; a deleted file whose folder is gone; an intent-to-add file retried after the move, one deleted by hand, and one that HEAD also has; a clean and smudge filter, after which the file is no longer listed; the deletion staged before step 3, with and without a staged half; a required one that fails; the index locked in step 3; no Recycle Bin.

### 2. Commit offers it
- [x] `app/commit.gd`: the column, press, question, move to Trash and messages.
- [x] `test/source.gd`, scenario `discard`, with a stand-in for the Trash: signs only where expected; cancel; edited file with a staged half; new file; deleted file; stale open diff and stale open text; a commit right after the Trash refused; edit while the question is open; Trash refuses, and reports success without moving the file; file created again after the move; failing restore, then repeated; index locked after the move; + then discard without waiting; confirm, then + on the same file and Cmd/Ctrl+Enter without waiting; an automatic fetch queued meanwhile; double click.
- [x] Existing Commit, live and unit suites pass. Screenshot of the signs and the question.

### 3. Records
- [x] CHANGELOG.md. One-line note in the source-control requirements.

## Risks

- Windows is not available here. The Recycle Bin path rests on Godot's source and needs a check by hand.
- Between step 2 and the move, another program can still write. That version goes to the Trash, so it can be recovered.
- Closing the window twice between the move and the restore leaves the file listed as deleted, with the edits in the Trash.

## Evidence, 2027-01-01

- **Trash probe**, macOS 27.3, headless Godot 4.8: a file and a link left their folder, the link's target stayed, and a missing file returned an error.
- **Filters**: in three throwaway repositories a restored file stayed listed right away, and left the list after 1.1 s and `git status` with filters on.
- **Flaky scenario `overtaken`**: it failed 3 of 31 times with this change and 0 of 17 on the base. The cause is outside both. Its main thread runs Git while the writer starts Git, and a probe without GitPal code showed one `OS.execute` waiting for an overlapping one in 4 of 120 tries. The commit the scenario makes meanwhile then lands too late.
- **Real Trash through the app** (scenario 7), macOS: an edited file was discarded, its committed version came back and it left the list. The same system call, run from a small Swift program, reported the destination in `~/.Trash` with the contents intact.
- **Suites**, macOS, Node 22, Godot 4.8: 7 `discard` helper tests, 17 other tests in `test/source.test.mjs` and 11 Commit scenarios pass on the final code. `test/repository.test.mjs` with the live and lane scenarios (26) and the desktop, launcher, preview, settings and theme tests (29) passed before the review fixes, which do not touch what they cover.
- **Order**: replacing `push_front` with `append` in a scratch copy makes the `discard` scenario fail.
- **Not verified**: anything on Windows. The rule that refuses a drive without a Recycle Bin is tested, but not on such a drive.
