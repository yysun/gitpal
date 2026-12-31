# Graph deck

Base 9299001. Implements [the requirements](../../../../reqs/2026/12/31/req-graph-deck.md). No migrations, dependencies or one-way changes. The snapshot is passed only between files of the same package.

## Decisions

- **Read.** Resolve HEAD's id once, then `git log -200 --branches <head>` with parents and full decorations. Plain date order, because `--date-order` and `--topo-order` can walk all history on every refresh. Then append any of HEAD's newest 100 commits not already listed. Then reorder that list of at most 300 in memory so every commit follows its listed children, otherwise keeping Git's order. Git can print a parent first when dates tie or a clock was wrong. HEAD is marked by id, never by decoration. Before a branch's first commit, read the other branches without HEAD. Code review showed the old handling hid them. A shallow clone's last commit gets an unlisted parent.
- **Layout.** One pass gives each row its own lane, the lanes entering it, passing it and leaving it. Rows draw independently, so scrolling and clipping need no extra state. Lane 0 is reserved for HEAD. An unlisted parent keeps its lane to the last row. Past eight lanes the spacing shrinks to fit the same width. The first build made extra lanes share the eighth, and screenshots showed unrelated branches joined into one line.
- **One path.** The sample workspace feeds the same layout, replacing its hand-drawn phases.
- **Rows.** The working tree is id -1 in live data, which already means "working tree" there. Code that used `head` as the first row uses `first()` instead. Selecting -1 from the graph, search or menu calls `working_tree()`. Back is the exception and only returns to the graph. `commits[-1]` would silently mean the oldest commit, so every lookup handles -1 first. Back from a working tree file keeps the Changes position. The count comes from `snapshot.working`, not from the selected commit's files.
- **Anchor.** Refresh restores the first row still listed, starting from the old top row and going down.
- **Size.** Panels 620/684/620 high, rows 32, overview box 1520 × 724. Focus uses 95% of the fit, so 1440 × 900 focused text is 90% of today's. The prototype's 782 would make focus smaller than overview.

## Phased Tasks

### 1. Reader supplies the graph
- [ ] `bin/repo.mjs`: `head`, and `parents` and `refs` ({name, kind}) per commit. Label from HEAD, not the first row.
- [ ] `test/repository.test.mjs`: merge, local-only branch, tag, remote ref, detached HEAD, HEAD older than 200 newer commits on another branch, asserting both HEAD and the other tip are present, with no duplicate ids. Two branches one commit apart with the same commit second, and a child dated before its parent, both list child before parent. Orphan checkout, empty repository and shallow clone.

### 2. Graph shows lanes, labels and the working tree
- [ ] `app/lanes.gd`: layout. `test/lanes.gd`: linear, fork and merge, octopus, unrelated roots, unlisted parents running to the end, more than 8 lanes, HEAD below other branches.
- [ ] `app/sample.gd`, `app/panel.gd`, `app/workspace.gd`: rows, labels, dashed link, search by label, HEAD in view (scroll from launch or Jump only when row 0 upward does not show it), anchors by commit id with the extra row. Row highlight fits the shorter row.

### 3. More rows fit
- [ ] `app/orbit.gd`, `app/panel.gd`: sizes above. Update coordinates in `test/navigation.gd` without dropping checks; assert 18 rows, and fill larger than focus larger than overview, including 560 × 360 and 1440 × 700.

### 4. Live behavior and docs
- [ ] `test/live.gd`: working tree row, branch created and committed elsewhere during an open patch, selection and offset kept. Delete the branch owning the top row. Refresh with the working tree row partly scrolled. Refresh across the 200 limit keeps both HEAD and the other tip, and an open pinned patch. Choosing the working tree from search opens its changes. Back from a working tree file keeps a scrolled Changes offset. Launch and Jump leave offset 0 when HEAD is on the first screen and scroll with 40 newer commits.
- [ ] README.md: graph contents, limit, labels, working tree row.
- [ ] Rendered check of `test/idle.gd` for zero static draws, and screenshots of a branching repository.

## Risks

Many local branches can push HEAD's older commits past the limit. HEAD's newest 100 are always listed, so its history never shrinks from today's.
