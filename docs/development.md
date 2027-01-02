# Developing GitPal

## Codex toolbar

Open the GitPal repository root in Codex Desktop and choose one of the [configured actions](../.codex/environments/environment.toml) from the toolbar’s **Run** menu. Both inspect the active worktree.

| Action | Command | When to use it |
| --- | --- | --- |
| **GitPal** | `npx --yes "github:yysun/gitpal" --open` | Run the GitHub default branch. |
| **GitPal Local** | `npm run dev` | Restart the local viewer automatically when source files change. |

Before using **GitPal Local** for the first time in a worktree, run `npm ci` at its root. Close any existing GitPal window for this worktree before switching actions. Local watches `app/` and `bin/`, ignoring generated `.godot/` files. Saving changes restarts the viewer at the launch worktree and resets the view. If startup fails, save a fix to retry. Close the viewer or press Ctrl+C to stop watching. Use `node bin/gitpal.mjs --open` for a single launch.

To add **GitPal** to another project, open that project in Codex Desktop, choose **Run → Add action**, name it **GitPal**, and paste `npx --yes "github:yysun/gitpal#semver:1.x" --open`, which runs the newest 1.x release. Omit `--yes` if you prefer to review the npm installation prompt.

## Tests and native helpers

Run `npm ci` and `npm test` in the GitPal checkout. Set GITPAL_TEST_ENGINE to the absolute Godot 4.8 executable path to include the headless lane layout, repository switching and Commit tests after importing the project. For navigation checks use Godot 4.8 with `godot --headless --path app --import` then `godot --path app --script ../test/navigation.gd`. To inspect another worktree with your local changes, switch to that worktree and run `node "/absolute/path/to/gitpal/bin/gitpal.mjs" --open`.

Run `node native/benchmark.mjs` to measure the watcher process alone in a disposable worktree. It reports working set, CPU time, percentage of one core and notification counts at idle and during sustained writes. CPU readings are limited by the system timer resolution.

Maintainers can rebuild the three helpers with Zig 0.14.1 using `node native/build.mjs` from the checkout root. Set `ZIG` to the compiler path if needed. The Mac cross-build uses minimal framework declarations and link stubs in `native/`. Test the resulting binaries on each target before release.

## Releasing

The launch commands follow the newest `1.x` tag, so users get a change only after it is tagged.

1. Raise the version with `npm version <version> --no-git-tag-version`. An open window suggests reopening only when this number changes.
2. Describe the release in `CHANGELOG.md` and run the tests, including the Godot ones. Push a branch and wait for the **Test** workflow to pass on Windows and macOS, then merge it to your local `main`.
3. Tag that commit with the same version and push both together:

```sh
git tag -a <version> -m "GitPal <version>"
git push --atomic origin main <version>
```
