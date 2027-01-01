# Commit scenarios

Use disposable Git repositories. `test/source.gd` covers these headless where possible.

1. Edit a tracked file, stage it, edit it again, add a new file and delete another. Press 3 twice. The first file is in both groups. Each half shows its own diff in the center, headed Staged or Unstaged, and the new file is all additions. Press 3: Changes lists files as before and the diff stays.
2. Press + on a file, − on it, then + on the Changes heading. Git status agrees after each. Double-click a +: only that file moves.
3. Select an unstaged file and edit it from outside. The diff follows and keeps its position. Stage it: the diff says there are no unstaged changes.
4. Type several lines including one that starts with `#` and the letters and digits that are viewer shortcuts, while a file is saved from outside. Press + on a file and Cmd/Ctrl+Enter at once. The commit has that message and that file, and HEAD moves in the graph.
5. Repeat with a pre-commit hook that fails. Its output is shown, HEAD stays and the message remains. Fix the hook and commit.
6. Stage another file from a terminal and commit before the list updates. Nothing is committed and the file is named. Repeat with a slow filter: press + and Commit, and stage the other file from a terminal before the first press finishes. Repeat by switching the branch: the new branch is named, and shown beside Commit after the refresh.
7. Merge a conflicting branch. Merge Changes is first, the merge message is in the box, Commit explains, and + asks while markers remain. Resolve, stage, commit: two parents. Repeat keeping our side everywhere beside an unrelated untracked file: the merge is recorded without that file. Abort a merge: the unedited message goes. Merge again: it returns.
8. In a repository with a clean filter and hooks, open, browse, view diffs and refresh. None run and the index file is unchanged. Staging applies the filter.
9. With nothing staged, commit and decline: nothing changes. Accept: every listed change is committed. Switch the branch while the prompt is open and accept: nothing is staged or committed. With a clean tree Commit says so.
10. Replace a tracked file with a folder holding an ignored file and stage the deleted file. Only the deletion is staged. Add a linked worktree inside the repository and stage the Changes group: it is neither listed nor staged.
11. Stop a rebase on a conflict, resolve and stage it, then commit. It asks to finish in a terminal and commits nothing.
12. Commit with a slow hook and stage another file from a terminal meanwhile. The commit succeeds and the view names the extra file. Repeat switching to another branch at the same commit: it names the branch.
13. With a slow filter press +, then open another repository. It opens after the stage ends, and the next press acts on it.
14. In History click a commit, then the uncommitted row, twice each. Panel 3 shows Changes, then Commit, with the message as it was.
15. Type a message with an input method such as Pinyin, in the overview and facing the panel. The candidates appear at the cursor and digits choose one. This needs a person.
16. Compare with VS Code on the same repository: groups, counts, letters and the effect of each press agree, apart from the differences listed in the requirements.
