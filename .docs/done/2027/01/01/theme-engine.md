# Theme engine

## Summary

Added GitPal Original and GitPal Light to the main menu. A workspace resolves named colors in memory and saves the selected theme separately from repository sessions. Open editors, Markdown and drafts retain their state. The original palette stays immutable.

## Verification

Godot 4.8 on Windows. Focused headless theme mapping, engine, workspace and session tests passed. Checks include replacing a disposable preference, failed save recovery, missing and malformed settings, restart, menu actions, actual Tree state colors, minimum window size and selected text with scroll. The session test needed access to the Godot user folder.

At 1280×800, 13 unchanged Original PNGs matched the phase 1 baseline byte for byte. The main menu gained the Theme entry. Zoomed Markdown after switching and resetting matched the cold-start render for each theme. Both Light menus were inspected with a selected and hovered row.

- AR risk: non-low — live view updates and saved user preference. AR review round: 3; reviewer: reused. AR passed: no blocking architecture flaws
- SA risk: non-low — selection during preview restyling. SA review round: 3; reviewer: reused. SA passed: no blocking scenario gaps
- CR risk: non-low — corrected tinted selection contrast, native hover roles and invalid version handling. CR review round: 4; reviewer: reused. CR passed: no major findings
- VR risk: non-low — checked both theme renderings, preference safety and state retention. VR review round: 3; reviewer: reused. VR passed: all acceptance criteria complete

## Notes

Milestones 6df73e4, 27c3857, ac81ce9, 56d64aa and d24e898. Full suite deferred by request. File import is outside phase 3. The application stores the current choice, not a library of custom themes.
