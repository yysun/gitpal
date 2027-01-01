# 3D navigation scenarios

Use the sample workspace in Godot 4.8. Drive actual input events and inspect camera projection, UI state and rendered output.

1. Launch twice. Check overview, HEAD and corner bounds. Double click blank headers, use number keys, arrows at limits and HUD buttons. Check centered square-on planes and immediate response with reduced motion. Focus each panel once and return to the overview. Check that corners return within 1 px. Zoom with background wheel, Alt-wheel on a side and pinch. Check anchor visibility and bounds. Fill twice and reset.
2. Drag both ways with tilt, release at ends. Cancel mid-drag by Escape, focus loss, capture loss and resize/scale, then send late release. Check stable pose and hit a projected row after resize. Test wheel and pan at limits, selection and scrollbar drags across edges, stationary context versus right drag, header action versus row. Interrupt travel by key and click and check single activation after settling.
   In the overview, after 1 or 3, and at full width with F, compare right-drag and middle-drag left with pressing D. Check that A returns to center. A right click without a drag opens the menu. Cmd or Ctrl changes nothing about a left-drag.
   Zoom History and an open file to 2×. Try each WASD key and pan by dragging, turned and straight. Check that movement stops at the edges on each axis where the panel overflows, selects nothing and is undone by Escape during a drag.
   Hold and tap W, A, S and D, two at once and while rotating. Release after opening search or switching windows and check that nothing keeps moving. Press R from a zoomed, turned and filled panel and from the overview.
3. Open search with Ctrl+K, type, try shortcuts, Escape. Check retained query/results and unchanged camera. Escape through transition, fill, overview, idle with diff unchanged.
4. Expand a folder and open a file. Select a merge below 50 newer rows. Check Changes follows it, open a diff and switch changes while facing Viewer. Scroll, select text, fill, simulate arrival and restore. Check unchanged diff, selection, scroll and update indicator. Alt+Left must restore merge at same pixel. Jump to HEAD and check marker.
5. Switch sample worktrees with open content. Deliver stale worktree, revision and file results and simulate local deletion. Verify correct content, named missing file and usable recovery.
