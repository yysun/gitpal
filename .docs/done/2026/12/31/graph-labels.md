# Graph labels

Since 2027-01-01 only a label's icon block has the color of its line. Names are neutral, and the open branch is bold with a colored outline instead of filled. Tinted names in a colored label read as if color showed the kind of branch. Every label shows, the last ones as icons when space is short, in place of "+N". A folder icon now means only a detached worktree: marking every branch open in a worktree confused the user, and the worktree picker already lists them. Lines are never gold, which means uncommitted changes.

## Summary

The user found worktrees, branches and the working tree hard to read. One thing had several names: a folder name on its tab, a branch name in the graph, a separate HEAD label and a separate remote label. Label colors showed the kind and did not match the lines. Changed on 2026-12-31 after a preview that the user approved.

- **One label for each branch**, in the color of its line. An icon shows a branch, a tag, or a folder for one that is open in a worktree. The open branch is filled, which replaces the HEAD label. Remotes at the same commit are part of the label.
- **Worktrees go by their branch** in tabs and in the graph. Detached ones keep the folder name.
- **The first row** says how many files are uncommitted. It is gold only when there are some.
- **Commits outside the open branch are faded**, except a selected one.
- **Up and Down** select commits, and can be held.

Label colors, the filled open branch, combined remotes and fading follow the Git Graph extension for VS Code. GitLens marks branches that are open in a worktree by their icon.

## Verification

Direct work: no requirements, plan or VR.

- Navigation, repository, live, lane and launcher tests pass. Label rules are checked in `test/lanes.gd`.
- Screenshots of this repository, and of long names, two remotes, nine labels, tags and a detached worktree, in the middle and at a side.

An independent review passed with four minor findings. Three are fixed.

## Notes

- A remote whose own name contains a slash is misread: `team/x/main` is not joined to `main`, and can be taken for a branch `x/main` of `team`. Knowing better needs another Git call on every refresh.
- Other worktrees show no uncommitted count. GitLens and GitKraken give each its own row. Here that needs a status read and a watcher for each. Left out on purpose.
- Fading makes the commits of another worktree harder to read. Opening its tab turns that around. If that is a nuisance, remove the fading first.
- At a side a remote can drop out of a label to keep the branch name readable. Search still lists it.
