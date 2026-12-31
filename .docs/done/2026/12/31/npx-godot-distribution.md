# npx-godot-distribution

**Pending release verification.** GitHub returned repository not found for yysun/gitpal. Local Windows results do not establish a published release or macOS support.

## Summary

Added a private npm launcher and a read-only Godot worktree snapshot viewer. GodotPal 1.0.0 resolves to 531f159. Local milestones 356ccbb, 933154c and 668b53b follow the supplied requirement baseline 80a7dbc.

## Verification

AR risk: non-low — external runtime dependency  
AR review round: 2; reviewer: reused

AR passed: no blocking architecture flaws

CR risk: non-low — launcher ownership and runtime dependency  
CR review round: 2; reviewer: reused

CR fixed: protected PID reuse now falls back to the bounded viewer handshake and heartbeat; rerun result passed

VR risk: non-low — public distribution, runtime verification and cross-application coordination  
VR review round: 1; reviewer: reused

Supported checkboxes in order are **3, 4, 5, 7, 12**. Runtime evidence for legacy adoption is Windows x64 only. Five Node tests passed. Packaged Windows launches confirmed worktree identification, isolation and relaunch. Focus acknowledgement did not independently establish foreground focus.

VR incomplete: GitHub tag resolution, both macOS targets, foreground focus and PeekPal coexistence, coordinated engine reuse and private-cache isolation, version changes, interrupted setup, failure injection and cache-clearing recovery remain unverified.

## Notes

The [plan](../../../../plans/2026/12/31/plan-npx-godot-distribution.md) records Windows test evidence, including one download across two cold GodotPal processes. PeekPal 35d1524 supports legacy adoption only. Resume the [distribution scenarios](../../../../tests/test-npx-godot-distribution.md) with accessible GitPal releases, both Mac architectures and a cooperating PeekPal build. Complete outstanding fault and recovery checks before final acceptance. No push or release was made.
