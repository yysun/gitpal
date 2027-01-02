# Uncommitted files of every worktree

The user found worktrees confusing: to see what was uncommitted in one, they had to open it. On 2027-01-01 they approved a sketch of Changes grouped by worktree.

- **Groups.** With more than one worktree and no commit selected, Changes lists the open worktree first, then others that have changes. Those without share the last row. A press on a heading folds it, and **Switch** opens that worktree.
- **Diffs.** A file of another worktree opens without switching. An open file carries its worktree (`root`, empty for the open one), because two worktrees can have the same path.
- **Commit** works only on the open worktree, as before.
- **Refresh.** Each refresh reads the status of every worktree, four at a time. The launch snapshot leaves the others out, and the first refresh adds them. The bundled watcher takes at most three folders, so each other worktree gets a watcher process of its own, unless a folder that is already watched contains it.

This replaces the note in [graph-labels](../../../2026/12/31/graph-labels.md) that leaves out other worktrees' uncommitted files. History still has one row for the open worktree. A gold dot marks every branch whose worktree has uncommitted changes; the user preferred that to another label color, because color means the graph line.

Direct work: no requirements, plan or VR. If refreshes get slow in a large repository with many worktrees, read the others less often than the open one.
