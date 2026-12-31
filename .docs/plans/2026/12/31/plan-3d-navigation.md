# 3D navigation

Base bb0924aef8cb6779112561060c96e7758ebe3e45. Entry includes the untracked REQ and HTML reference. No one-way changes. Preserve launcher ownership, acknowledgement, title and read-only snapshot access. No dependencies. Keep design source in place outside runtime packaging.

## Phased Tasks

### 1. Navigable sample workspace
- [x] Probe installed Godot 4.8 with a temporary scene for viewport texture and camera projection support before building. Require a valid viewport and round-trip coordinates.
- [x] Replace main.gd body UI with fixed 3D planes and persistent SubViewport panels, the HTML's alpine background and dark cyan interface. Fit analytically on resize. Share camera geometry with hit testing to avoid drift.
- [x] Route pointer ownership centrally, preserve stable and pre-fill states, handle interruptions, keyboard, gestures, dialogs, HUD and reduced motion.
- [x] Supply deterministic sample graph, files, changes, search, history and switch/update actions. Keep reading state independent of camera. Reject stale responses by request identity. Retain original snapshot via dialog.
- [x] Document controls and limits in README and add Godot scenario checks outside packaged app.

### 2. Verification
- [x] Run npm test for launcher regressions.
- [x] Exercise .docs/tests/test-3d-navigation.md in Godot including a rendered frame. Check startup diagnostics and inspect visual fit.

## Evidence

AR risk: non-low — coordinated camera, pointer and content changes
AR review round: 1; reviewer: new
AR passed: no blocking architecture flaws

Godot 4.8 projection probe returned a valid texture and 0.000043 px round-trip error. Milestone 0d79e43 passed 2,566 headless checks. Inspected rendered overview, diff and minimum-size overview.

CR risk: non-low — input capture and camera motion share state
CR review round: 1; reviewer: reused
CR blocked: graph selection during travel could leave Changes as the destination.
CR review round: 2; reviewer: reused
CR fixed: moving-panel clicks supersede earlier travel; rerun result passed

Milestone 23c963d verified with 2,573 headless and rendered assertions, including settled camera after a moving click. Windows x64, Godot 4.8 stable OpenGL compatibility. GodotPal clean import and temporary snapshot launch produced frame acknowledgement and heartbeat. Node 26.15.1 npm test passed all five launcher tests.
