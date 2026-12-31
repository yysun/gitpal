# Graph deck scenarios

Use disposable Git repositories and rendered Godot 4.8.

1. Open a repository with a merged branch, a branch one commit ahead of another made in the same second, an unmerged local branch, a tag and a remote ref. Every fork and merge can be followed by line, each ref is labeled, and HEAD is in the first lane.
2. Check out an old commit while another branch has 250 newer commits. HEAD is listed, marked and in view, and the other branch's tip is still listed at the top. The title names HEAD's commit. Repeat with 40 newer commits: launch and Jump to HEAD both show HEAD.
3. Edit a file, then select a commit and then the working tree row. The count matches status even while a commit is selected, Changes returns to the working tree, and opening the file shows its local text. Repeat in a repository with no commits, on an orphan branch (other branches stay listed) and in a clean one.
4. Scroll down, select a commit, open its patch, then commit on another branch and delete the branch owning the top visible row from a terminal. The patch stays. After Back the same commit is selected and the list continues from the next surviving row.
5. At 1440 × 900 count at least 32 rows and at 1000 × 650 at least 31 in the overview. Focus and fill each enlarge it. No label overlaps author or hash with ten lanes and long branch names.
6. Leave the window untouched for a second. No frames are drawn.
