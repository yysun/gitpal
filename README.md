# GitPal

## Why another Git GUI?

AI agents can handle most of our day-to-day Git work. What we still need is a lightweight, visually comfortable way to keep an eye on our repositories.

GitPal is designed primarily for reading. Glance at your repository status, browse commit history, and review changes as your agents work.

Instead of a status table to scan, GitPal reminds you only of what needs attention, most urgent first. You can act on many of them right there, for example to pull, push or remove merged worktrees, one or all at once. When everything is in order, they disappear. They cover:

- **Unfinished work:** conflicts to review, or a merge, rebase, cherry-pick or revert to finish.
- **Commits you could lose:** commits that are on no branch, in this worktree or another.
- **Out of sync:** commits to push or pull, a branch that has diverged, unpushed commits on your main branch while you work on another, or a main branch with no upstream.
- **Not merged yet:** a branch from the last 7 days with commits missing from your main branch.
- **Ready to clean up:** merged worktrees, worktrees whose folder is gone, and branches whose upstream was deleted.

The 3D workspace lets you bring what matters into focus from the angle and distance that feel most comfortable to you.

![GitPal showing reminders in the top bar above the file tree, commit history, and files changed by the selected commit](docs/gitpal.png)

## Quick start

With Node.js 22+ and Git installed, run this command in your repository to open GitPal.

```sh
npx "github:yysun/gitpal#semver:1.x"
```

The command also adds a GitPal shortcut if it’s missing: to **Applications** in your home folder on macOS, or to the **Start menu** on Windows. GitPal downloads its runtime on first launch. Next time, open **GitPal** from Spotlight or Start and choose **Open repository…**.

Windows x64 and macOS on Apple Silicon have been tested. macOS on Intel is unverified.

To review a diff, select a file in **Changes**, which lists the uncommitted files of every worktree. To commit, select the uncommitted files row in **History**, click **+** beside each file you want to stage, enter a message, and click **Commit**.

Open **•••** for settings. Under **Add GitPal to**, choose **Applications** (**Start menu** on Windows), **Codex toolbar** for the current project, or **Claude Code** for the `/gitpal` shortcut.

## For developers

From the GitPal repository root, run `npm ci`, then `npm run dev`. See the [development guide](docs/development.md) for testing and local setup.

## License

GitPal is available under the [MIT License](LICENSE).
