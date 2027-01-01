# Source Control view

Base 2b31cb8, branch `source-control`. Implements [the requirements](../../../../reqs/2026/12/31/req-source-control.md). No migrations, dependencies or one-way changes. An untested draft of the helper existed when this plan was written and is reviewed as part of the story.

> The flat view, its own diff and its input rules under Decisions are superseded by [commit-panel](../../../../done/2026/12/31/commit-panel.md). The Git writes are as described here.

## Decisions

View
- **A flat view in `app/commit.gd`**, not a fourth panel. The ring's geometry, order and tests assume three positions. A view in window space uses Godot's own text box, tree and focus, so typing, input methods, selection and folding need no forwarding. `panel.gd`, `sample.gd` and `orbit.gd` do not change.
- **Left** a `TextEdit`, the Commit button with a branch label, and a `Tree`. **Right** a read-only `TextEdit` colored like the Viewer's. Names, letters, prompts and the placeholder were read from the Git extension of an installed VS Code.
- **Input.** While the view is open, `workspace._input` leaves mouse events to the controls. Keys go to the focused message box; otherwise 0–5, Escape and Cmd/Ctrl+K work. Cmd/Ctrl+Enter commits from anywhere in the view. Escape leaves the box first, then the view. Any navigation (`focus`, `face`, `fill`, `zoom`), `open` and `working_tree` close the view, so a search result is never hidden behind it. A dialog takes focus from the box.
- **Groups are derived** from the two-letter status already in the snapshot. Two facts are added: `operation` (`merge`, `rebase`, `pick` for a cherry-pick or revert, or empty) and `message` (MERGE_MSG without comment lines, and empty during a rebase).
- **Diffs** are read on the view's own thread, without a dialog, and the newest selection wins. Background refreshes carry the selected file and group in fields of their own, because the Viewer may be following a file at the same time.
- **Merge message.** The view remembers, per repository, the last message it was given. When the given message changes, including to nothing, it replaces text that is empty or still equals the last one.

Writing
- **Two paths in `bin/repo.mjs`.** `repository()` keeps reading with filters, hooks and optional locks off. Only `write()` runs Git with the user's settings: staging without filters would commit whole large files instead of LFS pointers. It removes the variables Git itself lists as tied to another repository, pathspec modes, and npx's `npm_` variables.
- **Commits run plainly.** `git commit` gets no global options, because Git passes them on to hooks: `--literal-pathspecs` made a hook that checks `*.js` see no files and pass. `--cleanup=whitespace` keeps `#` lines whatever the user configured.
- **Exact paths** through `--pathspec-from-file=-`. Tracked files use `add --update`, which cannot pick up new files when a folder replaces a deleted file and accepts tracked files in ignored folders. Untracked files use plain `add`, skipping any that vanished. Git stages a nested repository as a link that the status then hides, so the view leaves out paths ending in `/`, and `write()` skips any path that holds a `.git`, or explains if none is left. Requests travel in a temporary file, because Windows limits command lines to 32,767 characters.
- **Locks.** Every write first waits up to a second for a locked index, as agents lock it briefly, and stops if it stays locked. The wait comes before the commit check, so that files staged meanwhile are seen. Git then runs once: running it again on a lock error could repeat hooks.
- **Commit check.** The view sends the branch label, HEAD and the staged names and letters it showed, and `write()` stops on any difference. Git carries staged files across a branch switch, so names alone could commit to an unseen branch. An edit restaged under the same name and letter is not detected. Stage-all-and-commit is one request: check, stage the files listed when the prompt opened, commit. A failing hook then leaves them staged, as in VS Code.
- **After the commit.** `write()` compares the new commit's names (against its first parent, or the empty tree) and the branch with what was sent, and answers with a notice if they differ. Files that hooks add are named too. The repository is not locked while hooks run.
- **Markers.** `write()` answers with a question, and the view repeats the request with the user's yes. Like a failure, a question ends the write, drops everything queued (a Commit and a waiting repository switch too) and releases input before it appears. Every prompt accepts input.
- **Own thread.** Writes do not use the existing worker, which swallows all input and opens a dialog. Input is blocked from the Commit press until the commit ends, so the message sent is the one on screen. Opening or reloading a repository waits until no write is running or queued, so an answer always belongs to the open repository.
- **Order.** A write answers with a fresh snapshot, applied through `merge_repo` before the next action. Every write makes an in-flight refresh obsolete. Presses during staging are queued and run after that, and a failure drops the queue. Commit captures branch, HEAD and staged files when pressed. When its turn comes it compares them with the fresh snapshot, ignoring only the files of the presses before it. A failed write answers with a fresh snapshot too, since part of a group may be staged. If the fresh read fails, the write still counts as done and the background refresh catches up. Until then a Commit is refused with that reason.
- **Time limit.** Five minutes, because hooks can run tests. Git's output goes to a file, so a write ends when Git exits even if a hook left a process running. If Git fails or runs out of time, it is called a failure only when HEAD and the branch are known not to have moved. The same goes for GitPal's helper dying before it answers. Otherwise the view says that HEAD moved, or that it could not find out, asks the user to check and keeps the message, because another program may have made the new commit.

## Phased Tasks

### 1. Repository helper reads diffs and writes
- [x] `bin/repo.mjs`, `bin/reader.mjs`: staged and unstaged diffs, `operation` and `message`, `write()`, requests from a file, fresh snapshot in the answer.
- [x] `test/source.test.mjs`, its own file so that it does not collide with the other branch: partly staged diffs; stage and unstage literal names, deletions, before the first commit, and a request over 1 MiB through `reader.mjs`; a tracked file in an ignored folder; a tracked file replaced by a folder holding an ignored file; a vanished file in a group; an untracked nested repository and a tracked file replaced by one, alone, in a group and in stage-all-and-commit; clean filter applied when staging and not when reading; index unchanged by reading; a hook that selects `*.js` and fails, a passing one, one that leaves a process running, and one that outlasts a shortened limit after the commit is recorded, also when a hook rewrites the message; message as typed with `commit.cleanup=strip`; refusal when the staged set, branch or HEAD changed and for a staged submodule, also in stage-all-and-commit, which then stages nothing; markers questioned, then a two-parent commit, also when resolved to our side beside an untracked file; `message` for merge and cherry-pick; rebase reported; a lock that goes away and one that stays; a file staged and a branch switched from outside while a hook runs, each named in the answer, and no notice for an ordinary merge or a first commit.

### 2. Source Control view
- [x] `app/commit.gd`, `app/workspace.gd`.
- [x] `test/source.gd`, run from `test/source.test.mjs` with real pointer and key events: open and leave by every route with the panels unchanged; stage and unstage a file and a group; + then Commit without waiting; the same with a slow filter while typing, and with an outside stage or branch switch meanwhile, which refuses; a refresh that started before a write; a file open in the Viewer while a diff is followed here; second press of a double click ignored; both halves of a partly staged file; arrow keys; Cmd/Ctrl+Enter with the list focused; an open diff following an outside edit in place; folding kept across a refresh; shortcut letters and digits typed into the box; text, cursor and focus kept across a refresh and staging; outside branch switch shown beside Commit; refused commit; accept and decline staging all; failing hook keeps the message; message per repository; merge prefill, abort, repeat and completion; rebase and empty cherry-pick explained; a failed stage cancelling a waiting open; + on a file with markers then Commit at once, answering no and then yes; opening another repository and typing during a slow stage and a queued commit; a search result opened from the view. Measure a refresh while typing with 20,000 untracked files.
- [x] Existing navigation, lane and live tests pass unchanged. `test/idle.gd`, and zero draws with the view open and the box focused.

### 3. Docs and window
- [x] README.md; one-line superseded notes in the two requirements named above.
- [x] Screenshots at 1440 × 900 and 560 × 360 with all groups and a typed message.

## Risks

- Another program can add to a commit while its hooks run. It is reported, not prevented.
- Between the check of the staged files and the start of Git lies a fraction of a second, or the staging itself when Commit stages everything. Another program that stages a file entirely within it gets that file into the commit. The view then names it. Preventing it would mean holding Git's own lock.
- A hook that waits for a terminal blocks the window for up to five minutes. Closing the window during a write finishes the queued presses first. Closing it again waits only for the running one and drops the rest.
- Filters are off when reading, so a filtered file staged right after its edit can stay listed under Changes until + is pressed again, and a modified LFS or encrypted file's diff shows its content rather than the pointer.
- Windows is not available here. Input methods such as Pinyin need a check by hand.
- Another session's `graph-worktrees` branch changes `workspace.gd`, `repo.mjs`, and README.md. The second branch to merge needs a small merge.

## Evidence, 2026-12-31

Story commits start at 961f614.

- **VS Code** (scenario 14): the Git extension of VS Code Insiders, run with an empty temporary profile, and GitPal's view worked through the same steps on two copies of one repository: a conflict, a partly staged file, new, deleted, recreated and type-changed files; stage a new file, stage a deletion, unstage, stage a resolved conflict, commit. After each of the six steps all three groups held the same files with the same letters. Both commits had two parents and kept a `#` line. Wording and layout were compared with the extension's source and screenshots, not by eye side by side. During the merge the extension's API reported an empty message box, although its source fills the box from Git's message as GitPal does.
- **Idle**: in a rendered window with no input, nine samples of two seconds (message box focused, unfocused, view closed, three rounds) drew 0 frames. Changing one label drew 1. Samples taken while the pointer moves draw frames, as before.
- **20,000 untracked files**, headless: the view opens in 240–380 ms, and the longest frame while typing through a refresh was 350–650 ms, and 1,170 ms once with every suite running at the same time. No typed key was lost.
