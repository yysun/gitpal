# Worktree indicator in the branch menu

## Summary

Branches checked out in another worktree show a right-aligned ↗. Hovering the arrow shows “Open existing worktree” and the worktree name. Selecting that branch opens its existing worktree. Available branches leave the action column empty.

## Verification

The live repository test in `test/live.gd` checks the arrow, alignment, destination tooltip and empty action column. It passed in the [final Windows suite](settings-window.md) with Godot 4.8. Native macOS interaction was not tested.

## Notes

Direct change `74efd91` followed the [picker contrast work](history-picker-contrast.md). The worktree name stays in the tooltip to leave room for branch names and upstream counts.
