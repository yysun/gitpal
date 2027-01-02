# Discard scenarios

Use disposable Git repositories. `test/source.gd` covers 1–6 headless with a stand-in for the Trash, except the failing filter in 6, which `test/source.test.mjs` covers.

1. Stage a file, edit it again, and press ↺ on it under Changes. The question names it and says staged changes stay. Cancel: nothing changes. Confirm: it equals the staged version, and the edits are in the Trash.
2. Press ↺ on a new file and confirm: it is in the Trash and no longer listed. Press it on a deleted file and confirm: it is back.
3. With a file's diff open, press ↺, edit the file from outside while the question is open, and confirm. Nothing is discarded and the reason is shown.
4. Make the Trash refuse: the file is unchanged.
5. Have another program write the file again right after it moved to the Trash. The new version stays, and the message says where the old one is.
6. Use a required smudge filter that fails, and then a locked index. The message says that the edits are in the Trash, and the file is listed as deleted. Fix the filter and press ↺ again: it is back.
7. On macOS, discard an edited file with the real Trash and open it from there.
8. On Windows, do the same with the Recycle Bin, then on a drive without one: it is refused. This needs a person.
