# Full-width mode

Back between opened files is superseded by [center-views](center-views.md). Viewer is now History or File.

## Summary

A panel can take the full width of the window, mainly to read code and diffs. Built step by step with the user on 2026-12-31.

- **Enter and leave.** Double-clicking a header or pressing F fills the window below the header with that panel. Either one again, or Escape, leaves. 1–3, 0, the arrow keys and a panel's number marker also leave. 1–3 still focus.
- **Neighbors.** The other two wait just outside the window, and rotating shows them. Clicking a title there fills that panel instead.
- **A mode.** Opening a file, diff or search result, Back and Jump to HEAD stay full width.
- **Commit to Changes.** At full width, one click on a commit or the working tree row opens Changes once it is read. Elsewhere it only selects.
- **Back.** It retraces the steps: diff, Changes, graph, or file, Files. Full-width Changes has its own Back.
- **Text.** It is the size of a focused panel. Fill used to enlarge it further. The graph gives the extra width to labels and subjects.

A scenario analysis then found four problems, now fixed:

- A view key pressed while dragging to rotate left the camera moving forever, so the window never went idle. This was older than full width.
- A selected commit could fall below the edge when focus or fill showed fewer rows.
- Opening content at full width reset an order made by dragging.
- Back went to the graph when the picked file was already open.

## Verification

Direct work: no requirements, plan, VR or independent review. The author did the scenario analysis.

- Navigation: 9,487 checks pass headless at normal and doubled pixel density. Each of the four fixes was undone in turn, and its test failed.
- Repository tests with Godot pass, and cover commit, Changes, diff and back on a real worktree. Launcher tests were not rerun, as nothing they cover changed.
- Headless probes, not kept as tests: turning shows both neighbors from 900 × 1600 to 5120 × 1440. Merge, empty and unreadable commits and a clean working tree behave at full width.
- Screenshots at 1440 × 900 showed the graph, Files, Changes and a turned view, and at 560 × 360 the graph. They predate the four fixes.

Idle use was measured against d8a3306, the version before, in three runs each. Apple M5, 1440 × 900 Retina window, this repository open, pointer input ignored in the last two runs of each.

| | Before | Full-width mode |
| --- | --- | --- |
| Frames drawn in 3 idle seconds, filled graph or file | 0 | 0 |
| Idle CPU in those views, share of one core | 1.3–2.3% | 1.7–2.4% |
| Texture memory | 107 MiB | 156 MiB |
| Process footprint, filled graph | 384–399 MB | 442–458 MB |
| Median frame while entering and leaving | 6.9 ms | 4.4–6.9 ms |

## Notes

- Every panel now reserves a full-width image, in every view. That costs about 58 MB, or 15%, at 1440 × 900. A 5120 × 1440 Retina window would need about 95 MiB more by calculation. Widening only the filled panel could save about 30 MiB at 1440 × 900, but would rebuild its image on entry. Left as is.
- Not tested by hand, with a trackpad or on Windows.
- `orbit.gd` works out who sits where at full width from the view, so the panel order itself does not change. Leaving while reading content from a side position does restore the usual order, because a narrow Viewer is hard to read.
- Nothing on screen says that turning shows the neighbors. In an open file, turn by dragging the header or with a right-drag.
- Dragging a header at full width turns the view and cannot swap panels.
