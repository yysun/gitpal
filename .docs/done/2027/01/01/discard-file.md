# Discard one file in Commit

**Pending: nothing was run on Windows.** The story stays open until scenario 8 in [the scenarios](../../../../tests/test-discard-file.md) is done by hand, or the user accepts shipping without it.

## Summary

Each file under Changes in Commit has a ↺ sign. GitPal asks first, moves the file to the system Trash, and then Git brings back its staged or last committed version. New files only move to the Trash, and deleted files come back. Nothing is discarded if the file, its staged version or its open view changed meanwhile, or if the Trash refuses it. The restore never overwrites a file, and a failure after the move says where the edits are.

Commits 1f62636 and d5730cf on `claude/merged-branches-reminder-d43417`, base 48c37a1.

## Verification

On macOS the helper tests, the Commit scenarios and the other suites pass. One file was discarded through the app with the real Trash. Details are under Evidence in [the plan](../../../../plans/2027/01/01/plan-discard-file.md).

`CR passed: no major findings`

`VR incomplete: Windows check of the Recycle Bin (criterion 3) and of the refusal on a drive without one (criterion 8)`

## Notes

- **If the Windows part is wrong**, someone who discards an edited or new file there could lose those edits for good. On a drive with a working Recycle Bin they can be restored from it. A volume mounted as a folder is checked against its host drive's Recycle Bin.
- **To finish**: on Windows, discard an edited file and open it from the Recycle Bin. Then try a drive without one, and a mounted folder if possible, and expect a refusal. Tick criteria 3 and 8 and update this record.
- The Commit scenario `overtaken` fails now and then because of the engine, not this change. The plan has the measurements.
