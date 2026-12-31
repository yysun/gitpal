# Live repositories
Use temporary worktrees A (text committed, modified locally) and B (unborn with untracked text) and a non-repo folder.
1. Start the workspace with launch snapshot A. Verify history, status, text search, file and initial commit patch match A.
2. Open the directory picker then cancel. Try the non-repo. A stays usable. Choose B and verify title, empty history, new files and cleared navigation. Edit B and refresh to see new data.
3. On macOS run node bin/gitpal.mjs from this checkout with dependencies installed. Confirm first frame, Cmd+K search, select another repository via the picker and inspect a file.
4. Scan the parent of A and B. Check both appear, select one from results then reopen the other from recent repositories.
5. Start outside Git. Verify the chooser appears, no .git is created, and opening A loads its data.
