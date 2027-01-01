# 3D navigation scenarios

Use the sample workspace in Godot 4.8. Drive actual input events and inspect camera projection, UI state and rendered output.

1. Launch twice. Check overview, HEAD and corner bounds. Double click blank headers, use number keys, arrows at limits and HUD buttons. Check centered square-on planes, 100 focus/reset cycles within 1 px, reduced motion immediate. Zoom with background wheel, Alt-wheel on a side and pinch. Check anchor visibility and bounds. Fill twice and reset.
2. Drag both ways with tilt, release at ends. Cancel mid-drag by Escape, focus loss, capture loss and resize/scale, then send late release. Check stable pose and hit a projected row after resize. Test wheel and pan at limits, selection and scrollbar drags across edges, stationary context versus right drag, header action versus row. Interrupt travel by key and click and check single activation after settling.
   Pan a zoomed panel with Cmd/Ctrl+drag and middle-drag, turned and straight, in fill, over the graph and over an open file. Check that it stops at the edges, selects nothing and is undone by Escape.
   Hold and tap W, A, S and D, two at once and while rotating. Release after opening search or switching windows and check that nothing keeps moving. Press R from a zoomed, turned and filled panel and from the overview.
3. Open search with Ctrl+K, type, try shortcuts, Escape. Check retained query/results and unchanged camera. Escape through transition, fill, overview, idle with diff unchanged.
4. Expand a folder and open a file. Select a merge below 50 newer rows. Check Changes follows it, open a diff and switch changes while facing Viewer. Scroll, select text, fill, simulate arrival and restore. Check unchanged diff, selection, scroll and update indicator. Alt+Left must restore merge at same pixel. Jump to HEAD and check marker.
5. Switch sample worktrees with open content. Deliver stale worktree, revision and file results and simulate local deletion. Verify correct content, named missing file and usable recovery.
