# Changelog

## Unreleased

- Markdown and HTML files have an Open in browser button in place of the icon.
- The File header names the version you are viewing only when it is not the file in your working tree.
- Changes says how many uncommitted files you have, or that there are none.
- Remove all merged worktrees at once, from the top bar or Reminders. Dismiss a worktree's reminder to keep it.
- Worktrees whose branch was merged by fast-forward are now offered for removal too.
- History shows the number of local branches and worktrees beside the number of commits.
- The GitPal shortcut now goes in the Applications folder of your home folder on macOS, or the Start menu on Windows. An existing desktop shortcut keeps working, and you can delete it.
- Discard the unstaged changes of one file in Commit. GitPal asks first, and moves your version to the Trash or Recycle Bin.
- History shows commits waiting to be pulled, and labels your main branch and its remote before other branches.
- Labels in History are easier to read: only the icon has the color of its graph line, and the branch you have open is bold. Every label shows instead of a count of hidden ones, and branches open in other worktrees look like any other branch.
- Changes lists the uncommitted files of every worktree. Open their diffs without leaving the one you are in, or switch to it from its heading. In History, a gold dot marks each branch with uncommitted changes.

## 1.0.0

The first release.

- Browse commit history, files and changes in a 3D workspace that updates as your agents work.
- Stage and commit changes, switch branches, and fetch, pull and push.
- See reminders for unfinished work, commits you could lose, branches that are out of sync or not merged, and worktrees ready to clean up.
- Remove a merged worktree together with its local branch and, if you choose, its branch on the remote.
- Fetch clears branches that were deleted on the remote. The Fetch button also updates tags that were moved there.
- Preview Markdown and images.
- Choose a theme, including your VS Code themes, and a background.
- Run GitPal with `npx` to open it and create a desktop shortcut if one is missing. You can also launch GitPal from the Codex toolbar or Claude Code.
