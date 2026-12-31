# Active repository refresh

## Summary

Milestone 1e2af8a connects native filesystem notifications to background reads and preserves the current workspace. The delivery commit strengthens coverage for staging during patch inspection and missed notifications.

## Verification

AR risk: non-low — native watcher lifecycle, cross-process signals and concurrent reads.
AR review round: 2; reviewer: reused
AR passed: no blocking architecture flaws

CR risk: non-low — asynchronous notification and backup timing.
CR review round: 2; reviewer: reused
CR passed: no major findings

VR risk: non-low — native watcher lifecycle and concurrent repository reads.
VR review round: 1; reviewer: reused

1. Complete. Real Git tests covered additions, edits with unchanged status, deletion, recreation, staging, commits and branch changes.
2. Complete. Godot retained framing, expanded folders, scroll anchors, text selection, Back history and patch identity across a branch switch.
3. Complete. Tests covered dialog deferral, transient failure recovery, switch isolation, linked metadata, pipe shutdown and a dropped notification. Code excludes demo and chooser from watching.

All AP tasks complete. CR passed round 2. Windows x64 passed all 10 tests and 2,573 rendered navigation checks. Native macOS remains unverified.

VR passed: all acceptance criteria complete

## Notes

Node 26.15.1 and Godot 4.8 stable ran the live scenarios with GITPAL_TEST_ENGINE set. The backup test advanced the timer after discarding a real signal. Manual refresh still resets the workspace.
