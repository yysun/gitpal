# GitPal 3D navigation

The Viewer is superseded by [center-views](req-center-views.md): History and File share its place.

Superseded in part: [graph-deck](req-graph-deck.md) changes the panel proportions.

Superseded on 2026-12-31 by the user: panels can be swapped by dragging a header and take the size and direction of their new position while the camera stays where it is, clicking a panel's title faces it without changing the order (until 2027-01-01 it brought the panel to the middle), opening content brings the Viewer there, a turned view stays where it is left instead of facing the nearest panel, and moves glide to rest instead of ending within 250 ms.

Story `3d-navigation` · 2026-12-31 · Requirements

## Problem and outcome

During a quick history check from Codex, a developer needs to read an angled side panel, inspect a diff and return to the same commit. The HTML prototype can swap panels when the user wants a closer view. Escape can also leave the diff while resetting the camera.

In the Godot workspace, keep Files on the left, Viewer in the center and Changes on the right. Let users turn toward any panel, read it straight on and recover the overview in one action. The center Viewer remains the primary surface for the graph and selected content.

## Acceptance criteria

### Framing and movement

- [x] Launch and restart open a level overview with all three panels visible, the vertical graph in Viewer and the current worktree's HEAD identifiable when present. No previous gesture or unfinished transition resumes.
- [x] Double-clicking a panel header's noninteractive area or pressing `1`, `2` or `3` focuses Files, Viewer or Changes respectively in one action. The panel is centered, level, front-facing and fully framed. Panel order stays fixed.
- [x] Left-dragging the background or a list turns the camera. Dragging right reveals Files and dragging left reveals Changes. On release, temporary vertical tilt levels out and the nearest panel faces the user. Movement stops at the outside panels and never exposes their backs.
- [x] Left and right arrows focus adjacent panels, starting from Viewer in overview and stopping at the ends. Visible controls provide panel focus, zoom and overview without requiring a mouse wheel or drag.
- [x] Background wheel, Alt+wheel over workspace content and trackpad pinch zoom smoothly in or out. Zooming in over an angled panel brings it squarely into view and keeps the targeted content visible. Zoom limits prevent losing the workspace. All content remains reachable by scrolling or zooming out.
- [x] Right-drag or middle-drag pans at any zoom, a zoomed panel up to its edges, keeping zoom, rotation and fill. Cmd and Ctrl do not change a left-drag. Escape during the drag restores the framing.
- [x] Holding `W`, `A`, `S` or `D` moves the view over a zoomed panel within the same edges, and a tap moves it a small step. It stops on release, Escape, a dialog or loss of focus. `R` straightens and recenters the faced panel at its usual size, keeping full width, or resets the overview.
- [x] `F` fills the available workspace with the focused panel, defaulting to Viewer in overview. A second press restores the prior framing and zoom. `0` restores the fitted overview directly from any camera view and, since 2027-01-01, puts swapped panels back in the default order of Files, History and Changes. Escape and `R` keep the order.
- [x] After 100 cycles through Files, Viewer, Changes and overview at a fixed window size, the panel edges return to their original screen positions within one pixel.

### Input and recovery

- [x] Plain wheel or trackpad scrolling over a panel scrolls its contents only, including at list boundaries. Text selection, scrollbar dragging and camera dragging keep their original purpose across panel edges until release or cancellation.
- [x] A stationary right-click retains its context action. A camera drag produces no trailing click, menu, text selection or file activation. Header buttons and file rows keep their own actions.
- [x] `Ctrl+K` opens search. While typing or using a dialog, navigation shortcuts do not move the camera or intercept text editing.
- [x] Each Escape handles only the first applicable action in this order — dismiss the active dialog, cancel a gesture or camera transition, leave maximize, restore overview, or do nothing in overview. Escape never navigates away from the current content.
- [x] Cancellation, pointer capture loss or switching to Codex mid-drag restores the last stable framing. Returning to GitPal requires a fresh gesture. A late release has no effect.
- [x] A new focus command or click during motion takes effect immediately. The last explicit action wins even after earlier transitions finish. A click activates the visible target exactly once.
- [x] Resizing or changing display scale refits the current view, cancels unfinished drags and keeps pointer targets aligned with visible rows. With reduced motion enabled, focus, maximize and reset take effect without animated travel.

### Git context

- [x] Camera actions alone preserve worktree, selected revision, file, active tab, expanded folders, search results, text selection and graph and diff reading positions wherever the content remains available.
- [x] Selecting a commit updates Changes while keeping the graph in view. Opening a file from Files focuses Viewer in File mode. Opening a changed file focuses Viewer in Diff mode. Choosing another change while already facing Viewer updates the diff without another camera trip.
- [x] Content Back (`Alt+Left`) returns from a diff to the previous content and reading position. Jump to HEAD explicitly focuses the graph at the active worktree's HEAD.
- [x] With at least 50 newer commits above a selected merge, open Changes, inspect a diff, maximize it and receive a new commit. The update is indicated without moving the camera or replacing the diff. After restoring the view and going Back, the same merge remains selected at the same visible row.
- [x] Switching worktrees clears selections invalid in the destination. Late results from an earlier worktree, revision or file cannot replace the current view. If a selected local file disappears, identify the missing file and keep the remaining navigation usable.

## Constraints and scope

Navigation is read-only. For this iteration use clearly labeled sample data and simulated updates instead of live Git. The HTML snapshot and [vertical graph mockup](../../../../design/peekpal-vertical-graph.png) are references. The fixed panel order and Escape behavior above take precedence over the prototype's header swaps and combined reset/back action.

Usability targets for normal motion are 150–250 ms per uninterrupted focus transition and under 10 seconds for a familiar user to locate HEAD, inspect a recent diff and return to Codex. These are evaluation goals pending representative hardware and user timing.

Excluded are free flight, unrestricted panning, panel rearrangement, additional windows, saved camera positions, head tracking, scenery animation, Git writes and new Git data integrations.

## Dependencies and open questions

No earlier requirements, plans or living docs were found to supersede or update. No blocking questions. Exercise refresh, switching and missing files with repeatable sample events. Live integration is deferred.
