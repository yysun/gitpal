# GitPal

Inspect recent commits, and review, stage and commit working tree changes in a native Godot window.

![GitPal showing the file tree, commit history, and files changed by the selected commit](docs/gitpal.png)

From the repository you want to inspect, run the development version with GitHub and npx.

```sh
npx "github:yysun/gitpal"
```

Windows x64 has been tested locally. macOS support is awaiting verification.

## Codex toolbar

Open the GitPal repository root in Codex Desktop and choose one of the [configured actions](.codex/environments/environment.toml) from the toolbar’s **Run** menu. Both inspect the active worktree.

| Action | Command | When to use it |
| --- | --- | --- |
| **GitPal** | `npx --yes "github:yysun/gitpal"` | Run the GitHub default branch. |
| **GitPal Local** | `npm run dev` | Restart the local viewer automatically when source files change. |

Before using **GitPal Local** for the first time in a worktree, run `npm ci` at its root. Close any existing GitPal window for this worktree before switching actions. Local watches `app/` and `bin/`, ignoring generated `.godot/` files. Saving changes restarts the viewer at the launch worktree and resets the view. If startup fails, save a fix to retry. Close the viewer or press Ctrl+C to stop watching. Use `node bin/gitpal.mjs` for a single launch.

To add **GitPal** to another project, open that project in Codex Desktop, choose **Run → Add action**, name it **GitPal**, and paste the npx command from the table. Omit `--yes` if you prefer to review the npm installation prompt.

## What you can see

On first launch GitPal opens the current worktree or, outside Git, the repository chooser. When you launch from the same worktree or folder again, GitPal restores the last repository, panel order and camera view, including full width, zoom, pan and rotation. Window size is shared across launch folders. Use the repository button beside **GitPal** to open another folder. Choose **Find local repositories…** to scan a parent folder for worktrees, including linked worktrees. The scan skips directory links, Git metadata and node_modules. Inaccessible directories or a 50,000-entry limit produce a partial result. Each candidate is checked when opened. Recent repositories last until you close the window.

The title shows the active root and branch. Repeating the launch command focuses the window associated with its original launch folder, even after switching.

GitPal watches the active worktree and Git metadata. It refreshes in place, keeping your framing, expanded folders, scroll position where possible, and selected commit or patch. Open local files update as you edit them. A deleted file shows a missing-file message until it returns. Updates wait while you use a dialog or drag.

GitPal waits for a short pause in writes before refreshing. During continuous writes it requests an update about every 15 seconds. A backup check runs after five quiet minutes to catch missed notifications. Minimizing the window suspends watching until you restore it. If GitPal repeatedly cannot read the repository, **Not updating** appears in the header. Click it for the reason and the time of the last read.

The repository watcher is a bundled C executable for Windows x64 or macOS Intel and Apple Silicon. It uses the operating system's filesystem notifications. No extra runtime or compiler is needed. Node.js still launches GitPal and handles individual Git reads.

**Auto-fetch** runs on opening a repository and every three minutes while the window is open and not minimized. It fetches all participating remotes without merging or pushing. Use **••• → Auto-fetch every 3 minutes** to turn it off for this launch folder. The menu also offers manual **Fetch** for Git’s default remote and details of the last background failure.

The button beside the branch in **History** follows the current branch’s upstream.

| Branch state | Action |
| --- | --- |
| Up to date or no tracked remote branch | **Fetch** refreshes the remote state. |
| Behind | **Pull** only fast-forwards. |
| Ahead | **Push** asks you to confirm the commit count and tracked destination. |
| Both ahead and behind | **Sync…** shows the counts and offers Fetch. Resolve divergence with a merge or rebase in a terminal. |

**Files** lists tracked and nonignored untracked paths. Open a file for its current local text. The center shows **History** or **File**, one at a time, and the last panel **Changes** or **Commit**. The name of the other one is in the header. Click it to switch. **History** draws the 200 newest commits of HEAD, your local branches and other worktrees, and always at least HEAD's newest 100. Lines join each commit to its parents, with HEAD's line on the left. A label has the color of its line, and its icon shows a branch, a tag, or a folder for a branch that is open in a worktree. The branch you are on is filled. `main | origin` means that `origin/main` is at the same commit. Commits outside your branch are faded. The green dropdown above History lists local branches. Beside each branch in the list and the current branch in the header, `2↓ 1↑` means two commits behind and one ahead of its upstream. GitPal hides the counts when no upstream is available. Choosing a local branch runs `git switch`, carries over compatible edits and updates the counts for that branch’s upstream. If another worktree already has the branch open, GitPal opens that worktree instead. The blue dropdown shows the current worktree name. Use it to change worktrees while keeping your framing. A `+2` label means two more. Search finds commits by full label. Commits that only a remote branch, tag or stash can reach are not listed.

Glowing reminder buttons in the header highlight conflicts, unfinished operations, detached HEAD, diverged branches, merged or missing worktrees, upstream issues and unpushed commits. The cyan glow pulses gently. When the buttons overflow, they scroll in a loop. Hover to pause scrolling or enable Reduced motion to stop both animations. Open **••• → Reminders** for the full list. Push asks for confirmation. **Remove** asks before removing a merged linked worktree and deleting its local branch. GitPal rechecks the merge and stops for local changes or untracked files. Ignored files and folders require a second confirmation. GitPal uses Git’s non-forced removal and branch deletion commands. If Git refuses branch deletion, the branch remains after worktree removal. Use **×** to dismiss an item for this session and **Restore dismissed** to bring it back.

Reminders use local Git data, including the last fetched tracking refs. GitPal flags other worktrees whose branch is strictly behind the local branch named by origin/HEAD, falling back to main or master when origin/HEAD is unset.

**File** opens Markdown in **Preview**. Choose **Text** to see the source. Local PNG, JPEG and WebP images display on their own or inline in Markdown. Image previews are limited to 8 MiB and 16 megapixels per document, with a maximum of 8192 pixels per side. Remote and unavailable images show their descriptions. Staged and historical Markdown use descriptions too, so they never show images from a different revision.

The **↗** icon opens Markdown or HTML in your default browser, including from **Diff**. Markdown becomes a styled HTML page with raw HTML escaped. Refresh the browser to see local edits. For staged or committed Markdown, the browser shows images from the same Git revision, up to 8 MiB total. HTML snapshots omit working-tree assets. Click **Preview** on a Markdown diff to read that version inside GitPal.

Only open HTML pages you trust. GitPal starts a temporary localhost server for the page and web assets under its directory. For working-tree HTML it also serves stylesheets and shared assets from the repository’s `assets`, `static`, `css`, `js`, `images`, `fonts` and `data` folders. Root-relative URLs start at the worktree root. Hidden files and symbolic links are excluded from HTML serving. The server stops after 15 minutes of inactivity, when you open another page, reload the repository or close GitPal.

Files opened from **Changes** start as a **Diff**. Press Space to switch between a file and its diff. Code files show line numbers, and long lines scroll horizontally. Prose files such as README and LICENSE wrap at the edge of the panel. In a commit, Text is the file as it was there. In the working tree, Diff shows staged and unstaged edits together, and an unchanged file has none. Its header names the commit a diff belongs to, or the working tree. It stays open, in the same place, while you look at History or select other commits. Opening another repository or worktree, or **Refresh repository**, closes it. A file opened from Changes also shows its position, such as `2 of 7`, with arrows to the previous and next file of that list.

**Changes** starts with Git status (index and worktree columns). Select a commit in History to see its changed paths, then choose a path for the patch. Merges compare against the first parent. Renames appear as deletion and addition. Select the first row of the graph, which counts the uncommitted files, to open **Commit**. Use **••• → Refresh repository** to reload and reset the view.

**Commit** works like the Git view in VS Code. It has a message box, a **Commit** button with the branch it commits to, and your files under Merge Changes, Staged Changes and Changes. Press **+** or **−** to stage or unstage a file or a whole group, and a group's title to fold it. Select a file to see that half of its changes in the center, headed **Staged** or **Unstaged**. Up and Down move through the list after you click in it, and [ and ] through the group. Cmd+Enter (Ctrl+Enter on Windows) commits, or first faces Commit if it is out of sight. With nothing staged, Commit offers to stage everything. While you type a message, every key goes to it. Press Escape or click elsewhere to use the shortcuts again. Commit always lists the working tree, whichever commit is selected. Each repository keeps its unsent message until you close the window. Closing during a stage or commit first finishes what you pressed, and the window stays open if that fails. Close again to skip what has not started.

Only open repositories you trust. Fetching (including auto-fetch), pulling, pushing, switching branches, removing worktrees and branches, staging and committing use your own Git settings, so they **can run filters, hooks and signing configured for the repository**, as VS Code and a terminal do. Nothing else in GitPal runs them. Commit stops if the branch or the staged files changed since the list was drawn, and reports files or a branch change that arrived while hooks were running. A write is stopped after five minutes. GitPal does not discard, amend, force-push, continue a rebase, stage single lines, or list submodules and nested repositories here. A rename appears as a deletion and an addition.

Everywhere else GitPal skips submodule changes, disables clean filters (so some files can appear modified), and skips link previews. Text previews are limited to 512 KiB and Git command output to 16 MiB.

- Drag the background or a panel's list, or right-drag anywhere, to rotate the view. In an open file or diff, dragging selects text. It stays where you leave it. Double-click the background or press Escape to straighten it. The overview also leans slightly toward the pointer, unless Reduced motion is on.
- Drag a panel by its header to another position to swap them. They trade size and direction as you drag, so bring one to the middle to enlarge it. Escape puts them back. At full width, dragging the header rotates the view instead. The numbers stay with their panels.
- Click a side panel's title to bring it to the middle. Click the History or File title to restore the usual order. Opening a file, a diff or a commit from search also does.
- Press 1, 2 or 3 to face a panel, and 0 for the overview. Press 2 again to switch between History and the open file, and 3 again between Changes and Commit.
- Press Space to switch the open file between its text and its diff. Each keeps its place.
- Press Up and Down to select the commit above or below. Hold to keep going.
- Press [ and ] for the previous and next file of the list in Changes that the open one came from. They stop at the ends.
- Double-click a header or press F to give that panel the full width of the window, and again to go back. Rotate the view to see the other two. Opening a file, a diff or a search result keeps the full width. Selecting a commit there opens its changes, and Back returns list by list. Press the number of another panel or an arrow key to face it with its neighbors beside it, and 0 for overview.
- Use `=` or `+` to zoom in and `-` or `_` to zoom out. Tap for one step or hold to zoom continuously. The number pad's `+` and `-` work too.
- Scroll inside a panel. Use Alt+wheel, pinch or the background wheel to change framing.
- Use **••• → File viewer font…** to choose a font for file text, diffs and Markdown code. Ctrl+wheel (Command+wheel on macOS) changes the text size, including in Markdown previews. GitPal remembers the font and size for each launch folder.
- Ctrl-drag, Cmd-drag, or middle-drag to pan in the overview or on any panel. Drag left to look right, just like pressing D. Zoom and rotation stay. Press Escape during a drag to undo it.
- Hold W, A, S or D to pan up, left, down or right in the overview or on any panel, even before zooming. Tap for a small step. You can rotate with the mouse at the same time. Press R to recenter and straighten the view at its usual size.
- Select a commit, then a changed file for its diff. Back or Alt+Left returns to History. Ctrl+K (Cmd+K on Mac) searches commits and files. Escape dismisses a dialog, cancels movement, leaves fill or returns to overview, one step at a time.
- Use **•••** for reduced motion and the text snapshot of history and status.

## Launch

Target platforms are Windows x64 and macOS Intel or Apple Silicon. Use native Node.js 22 or newer, npm with npx (tested locally with Node 26 and npm 11), Git on PATH and a graphical desktop. No separate Godot installation or account is needed.

Run from anywhere inside the worktree. Quote the entire specifier. The following commands require published release tags.

```sh
# Latest stable GitHub semver tag
npx "github:yysun/gitpal#semver:*"

# Exact release, once tagged
npx "github:yysun/gitpal#1.0.0"

```

Use a trusted Node/npm environment and trusted Git installation. npm runs before GitPal and can use local configuration and executable search paths. Only approve the npx install prompt for the expected source. A missing tag should fail. Check the spelling and available tags before retrying.

On first use allow GitHub access for npm source retrieval and potentially a large official Godot 4.8-stable download. GodotPal verifies the engine and imports a private project copy. Another launch can wait for setup. Repeating the command requests focus for the existing worktree window. Close that window before switching versions. Different linked worktrees can stay open together.

## Recovery

* Before the GitPal banner, check `node -v`, `npm -v`, `git --version`, npm execution policy, proxy and GitHub permissions. Check tags with `git ls-remote --tags https://github.com/yysun/gitpal`. Resolve npm errors with your administrator if necessary. Clearing npm's cache can force another source retrieval.
* For engine errors, check connectivity, free space, permissions and file locks. Retry after setup or import interruption. Under `%LOCALAPPDATA%` on Windows or `~/Library/Caches` on macOS, shared engines live in `Pal/runtimes/godot/4.8-stable/<platform>`. Close apps using a rejected entry and remove only the identified invalid executable or bundle before retrying. Leave other versions and application data intact.
* On macOS, GitPal uses the shared runtime even if you have the Godot editor installed. Verified legacy PeekPal engines can be copied without changing the original. Older PeekPal releases still use their own cache and may download separately.
* Imports live under `GodotPal/imports` by source location, engine, platform and content. A new npm path may require a fresh import. For viewer errors check display support and `Godot/app_userdata/GitPal/logs` under %APPDATA% or ~/Library/Application Support. GitPal keeps window records under `GitPal/windows` in the local cache. Dead sessions can be relaunched.

## Development

Run `npm ci` and `npm test` in the GitPal checkout. Set GITPAL_TEST_ENGINE to the absolute Godot 4.8 executable path to include the headless lane layout, repository switching and Commit tests after importing the project. For navigation checks use Godot 4.8 with `godot --headless --path app --import` then `godot --path app --script ../test/navigation.gd`. To inspect another worktree with your local changes, switch to that worktree and run `node "/absolute/path/to/gitpal/bin/gitpal.mjs"`.

Run `node native/benchmark.mjs` to measure the watcher process alone in a disposable worktree. It reports working set, CPU time, percentage of one core and notification counts at idle and during sustained writes. CPU readings are limited by the system timer resolution.

Maintainers can rebuild the three helpers with Zig 0.14.1 using `node native/build.mjs` from the checkout root. Set `ZIG` to the compiler path if needed. The Mac cross-build uses minimal framework declarations and link stubs in `native/`. Test the resulting binaries on each target before release.

## License

GitPal is available under the [MIT License](LICENSE). [GodotPal](https://github.com/yysun/godotpal) manages the runtime. Godot is distributed separately under its [license and notices](https://godotengine.org/license/).
