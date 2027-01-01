# Centralize design tokens

## Summary

Moved the native UI palette, shared type sizes, radii, shadows and state opacities to app/design_tokens.gd. Names follow VS Code workbench roles in GDScript convention where they match. Graph lanes, branch and worktree accents retain GitPal-specific names. Markdown resolves link and quote roles before rendering.

## Verification

On Windows with Godot 4.8, all 14 sample PNGs at 1280×800 were byte-identical before and after 1d9b741. Coverage included overview, focused and narrow panels, menus with hover, tooltip and keyboard selection, dialog, diff with Commit and Markdown at two sizes. A filtered Node run passed 22 checks including headless live repositories, lanes and Commit. The session round trip and 5,076 rendered navigation checks passed.

- AR risk: low — static defaults and internal formatting. AR review round: 1; reviewer: not applicable. AR passed: no blocking architecture flaws
- SA risk: low — existing image boundaries and zoom paths. SA review round: 1; reviewer: new. SA passed: no blocking scenario gaps
- CR risk: low — checked the full scoped diff, matched measurement and draw sizes, validated escaped markup and preserved picker states. CR review round: 1; reviewer: not applicable. CR passed: no major findings
- VR risk: low — all phase 1 tasks evidenced by source review and focused checks. VR review round: 1; reviewer: not applicable. VR passed: all acceptance criteria complete

## Notes

Full suite deferred until completion of all phases by user request. Browser CSS, theme import, persistence and switching are outside this phase. The visual comparison covers the sampled states on this renderer.
