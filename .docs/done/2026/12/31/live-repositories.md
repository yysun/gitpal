# Live repositories
Native Mac verification pending.

## Summary
Connected the workspace to real Git data, added local discovery, recent roots, switching and refresh. Outside Git the chooser opens. Local milestones f0dade5, 04702a0 and a1c1c1d.

## Verification
AR risk: non-low — Git and filesystem boundaries.
AR review round: 3; reviewer: reused
AR passed: no blocking architecture flaws

CR risk: non-low — worker and UI share request state.
CR review round: 3; reviewer: reused
CR fixed: canonical root validation, asynchronous scroll restoration, worker serialization and Mac test inputs. Rerun result passed.

VR risk: non-low — live Git access, repository switching and native platform behavior.
VR review round: 1; reviewer: reused

Criteria 1–4, 6 and 7 complete. Windows Node 26 passed all 9 tests, including real Git and headless Godot switching. Rendered Godot 4.8 passed 2,573 navigation checks. The launcher opened the chooser outside Git and acknowledged repeat focus. Picker cancellation was simulated. CR passed after fixes.

VR incomplete: criterion 5 and E2E scenario 3 require a native Mac to confirm launch, Cmd+K, directory selection and file preview.

## Notes
The npm dry run includes `bin/reader.mjs`. Window ownership stays tied to the launch directory. Recent repositories last for one window.

Windows scenarios 1, 2, 4 and 5 passed. Run [scenario 3](../../../tests/test-live-repositories.md) on Intel and Apple Silicon Macs and record the results before closing criterion 5. This commit records the current verification status. The later GitPal Local auto-reload work is separate.
