# Settings window

## Summary

Replaced the flat ••• menu with a projected workspace and appearance window. Added shared background and motion preferences, put all three shortcut destinations on Workspace and removed images from theme rows.

## Verification

- AR risk: non-low — projected input, persistent choices and shortcut access. AR review round: 6; reviewer: reused. AR passed: no blocking architecture flaws
- SA risk: non-low — background selection and concurrent windows. SA review round: 5; reviewer: new. Earlier scenarios identified missing checks for late image selection and stale windows. Both were added. SA passed: no blocking scenario gaps
- CR risk: non-low — modal input and shared preferences. CR review round: 1; reviewer: reused. CR passed: no major findings

VR risk: non-low — projected input, persistent settings, and shortcut actions.
VR review round: 1; reviewer: reused

All seven criteria and all planned tasks are supported by the reviewed commits, tests, documentation, and screenshots. Rendered checks covered default and light themes, minimum and normal sizes, doubled density, direct shortcuts, and text-only themes with a saved checkmark. Interaction tests covered input isolation, rollback, image handling, and independent global and per-folder settings.

The Godot-enabled rerun passed 75/75 with zero skips. Both navigation runs passed 5,076 checks each. Refresh and idle initially failed and passed on retry without relaxed limits. Verification ran on Windows, with no native macOS run.

VR passed: all acceptance criteria complete

## Notes

The 75-test run completes the deferred suite checks for [design tokens](centralize-design-tokens.md), [color mapping](vscode-theme-mapping.md), [the theme engine](theme-engine.md) and [theme discovery](vscode-theme-discovery.md). It also covers [file import](vscode-theme-import.md) and the [worktree indicator](worktree-arrow.md). The final picker uses text and a checkmark. GitPal Original remains the only built-in theme.

Milestones 1410e75 and 2a0f485. The refresh case took 58.7 seconds against its 60-second limit. Native file selection was exercised through callbacks with disposable preferences.
