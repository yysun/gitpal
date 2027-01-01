# Center views scenarios

Use a disposable repository with two commits that change the same file, several changed files each, and Godot 4.8.

1. Launch. History is in the center, and pressing `2` again changes nothing. Open a diff, scroll and select text, press `2` until History shows, then `2` again. The diff, its position and selection are as they were. Repeat at full width, facing Changes, and with Files swapped into the middle.
2. Open the first change of a commit and press `]` to the last, then once more, then `[`. The count, header and Changes highlight follow and stop at the ends. Back goes to History once.
3. Open a diff, press `2`, select the other commit, press `2`. The header still names the first commit and `]` continues in its list. Open the same path from Changes. It shows the second commit's patch.
4. Open a changed local file from Changes, scroll and select, press `2`, edit it on disk, press `2`. It shows the edit in the same place. Repeat with CRLF endings. Commit it and the change before it from a terminal. The count goes, and `]` opens the next remaining change without skipping one.
5. Open a file from Files and from search. There is no count, and `]` does nothing. Open the same file from Changes: the count appears. Open it from Files again: it goes.
6. Switch worktree by tab with a file open. History shows and `2` does not switch.
7. Open a changed local file from Changes. It shows its diff. Scroll, press `Space`, scroll the text, press `Space` twice. Both places are kept. Edit the file on disk: the side on screen follows. Press `]`: the next file shows the same side. Open an unchanged file from Files: `D` does nothing.
8. Open a diff from an old commit and press `Space`. It shows the file as it was then, not as it is now.
