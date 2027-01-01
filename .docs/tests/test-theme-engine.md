# Theme engine checks

1. With a disposable missing preference, open the app. Verify Original against the previous sample renders, allowing for the new Theme menu. Open both pickers and check current and selected states.
2. With a draft, selected diff text, zoom and scroll set, use the Theme menu to switch to Light. Check colors, state retention and both pickers. Select a passage in scrolled Markdown and verify selection range, copyable text and scroll after switching and resetting. Cancel the chooser and confirm no change.
3. Recreate the workspace from the preference. Apply a named sparse VS Code palette with conflicting accents, opposing panel and dropdown backgrounds, transparent colors and low contrast. Verify thresholds and a second launch without the source. Reset to Original and reopen.
4. Load malformed, unsupported and missing preferences. Attempt invalid choices and an unwritable destination. Verify fallback on startup and no change to the active selection on failure.
