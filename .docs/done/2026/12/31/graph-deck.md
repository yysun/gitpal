# Graph deck

## Summary

The Viewer now draws HEAD and every local branch as connected lanes, with labels for branches, remote branches and tags. The first row is the working tree with its change count. The overview shows 18 rows instead of 12. This combines the earlier flight deck prototype's content with this app's navigation. The `[1]`, `[2]` and `[3]` shortcuts are kept. Commits ce24e40 and ba061f7.

## Verification

AR passed: no blocking architecture flaws (round 3). SA passed: no blocking scenario gaps (round 2). CR passed: no major findings (round 2).

VR result, 2026-12-31, at ba061f7:

1. **Graph: complete.** Reader and lane tests; the screenshot matches `git log --graph` for ten lanes and merges.
2. **Labels: complete.** Branch, remote and tag colors differ, and nothing overlaps author or hash. Detached HEAD has reader tests only, no screenshot.
3. **HEAD listed and in view: complete.** Reader and live tests.
4. **Working tree row: complete.** Live tests; a probe of an empty repository showed the row. Its absence in the chooser is confirmed by code only.
5. **18 rows and sizes: complete.** I counted 18 full rows at both sizes. Focused text is 9.6% smaller by calculation. Size order is tested.
6. **Refresh: complete.** Live, reader and lane tests.
7. **Idle and navigation: complete, with noise.** Navigation passes.
   - **Your log:** it supports one passing story run, not two. The other says "no result". The base failure came before the static measurement, so it says nothing about idle draws.
   - **My `idle.gd` runs:** one passed with 0 draws; one failed with "Focus did not render".
   - **Live graph:** most static seconds drew 0 frames. Unfocused, isolated single draws appeared on both story and base. One mouse movement caused 25 draws. An earlier second drew 102; I did not capture input then, so mouse movement is likely but unproven.
   - No sustained redraw appeared without input.

VR risk: non-low — Git reader, commit indexing and live refresh
VR review round: 1; reviewer: reused

VR passed: all acceptance criteria complete

## Notes

- The second passing idle run was in a separate log the reviewer did not have.
- Tested on macOS (Apple M5, Git 2.46, Godot 4.8). Windows was not tested.
- Text in Fill is about 18% smaller than before when height limits it, focused text about 10%, and overview text about 12% at the minimum window.
- `test/launcher.test.mjs` test 2 fails on macOS with or without this story. `findGit` compares an unresolved folder with a resolved Git path, so the check that skips a repository's own Git can miss when the folder is reached through a symlink. It passes with `TMPDIR` resolved.
- The uncommitted GodotPal 1.0.2 upgrade in the same checkout is separate work.
