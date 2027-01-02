# Graph deck

Story `graph-deck` · 2026-12-31 · Requirements

The row count and text sizes below are superseded by [denser-panels](../../../../done/2026/12/31/denser-panels.md), and the size of filled text by [full-width-mode](../../../../done/2026/12/31/full-width-mode.md). [source-control](req-source-control.md) ends the read-only rule for its own view.

The look of labels, tabs and the working tree row is superseded by [graph-labels](../../../../done/2026/12/31/graph-labels.md).

Later the same day the user asked for worktrees too. The graph also labels the repository's other worktrees by folder name, and lists the commits of detached ones. With more than one worktree, tabs above the graph show them all in a fixed order and switch the window between them, keeping the framing.

## Problem and outcome

Someone checking a repository from Codex cannot see how branches relate. With real repositories the Viewer draws unconnected dots, reads only HEAD's history and labels nothing but HEAD. It shows 12 commits and leaves wide empty bands above and below.

Bring over what the earlier flight deck prototype did better (lanes, branch labels, a working tree row, more rows) and keep what this app does better (square-on panels, quick recovery, readable text, zero idle redraws). The user chose this combination on 2026-12-31.

## Acceptance criteria

- [x] The graph shows recent commits from HEAD and every local branch. Lines connect each commit to every listed parent, including commits made in the same second, so forks and merges can be followed. A line whose parent is not listed runs on to the end, so it does not look like a first commit. HEAD's first-parent line stays in the first lane.
- [x] Local branches, remote branches and tags on listed commits are labeled and distinguishable. HEAD, attached or detached, is always marked. Long or numerous labels never cover the subject's column, author or hash, and search finds a commit by its full label.
- [x] HEAD is always listed, even when other branches have many newer commits, and those branches stay listed too. At least HEAD's newest 100 commits are available, as today. Launch, switching repositories and Jump to HEAD bring it into view, without scrolling when it is already visible at the top of the graph. The window title still names HEAD's own commit.
- [x] The first row is the working tree with its number of changed files, or that it is clean, joined to HEAD by a dashed line. Selecting it shows working tree changes. It is absent in the repository chooser, and present before the first commit.
- [x] An overview shows at least 18 graph rows, up from 12, at 1440 × 900 and at the default 1000 × 650. At those two sizes overview text keeps its size and focused text is at most 10% smaller. Fill stays larger than focus, and focus larger than overview, at every supported size.
- [x] Automatic refresh with branches changing keeps the selected commit, open patch and reading position, including when the commit at the top of the view disappears. Many lanes, unrelated histories, shallow clones and commits dated before their parents still draw correctly.
- [x] A static window still draws no frames, and existing navigation behavior is unchanged.

## Constraints and scope

The `[1]`, `[2]` and `[3]` panel shortcuts and markers stay (user, 2026-12-31). Read-only. No new dependency, setting or continuous animation. Reading history must not require walking the whole repository.

Cost accepted for the extra rows: filled text is about 18% smaller than today when height limits it, and overview text about 12% smaller at the minimum window. Zoom still enlarges both. Labels honor the user's `log.excludeDecoration` setting, but HEAD is always marked.

Not included: depth effects on the graph, the paper plane, moving scenery, free turning, the wall of projects, Git writes, and commits reachable only from tags, stashes or remote branches. Since 2027-01-01 commits waiting to be pulled are listed: those on the upstream of a local branch that is behind it.

Supersedes the "last 100 commits" of HEAD in [live-repositories](req-live-repositories.md) and the panel proportions of [3d-navigation](req-3d-navigation.md). Changes README.md. The local `.docs/design/DESIGN.md` describes the prototype and is reference only.

No blocking questions.
