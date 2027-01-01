# GitPal troubleshooting

## Common problems

- **GitPal won't start.** Run `node -v`, `npm -v`, and `git --version` in the same terminal. Check that you can reach GitHub and have enough disk space for the first download.
- **The command brings back a different project.** Launching again from the same folder focuses its existing window, even if you switched repositories. Use the repository button to change projects.
- **Changes look out of date.** Restore the window if minimized. Click **Not updating** for details, or choose **••• → Refresh repository** to reload. Refreshing closes the open file or diff and resets the view.
- **A preview is missing.** Text previews are limited to 512 KiB. Local PNG, JPEG, and WebP previews are limited to 8 MiB and 16 megapixels per document. GitPal skips symbolic link previews and submodule changes.

## Recovery

* Before the GitPal banner, check `node -v`, `npm -v`, `git --version`, npm execution policy, proxy and GitHub permissions. Check tags with `git ls-remote --tags https://github.com/yysun/gitpal`. Resolve npm errors with your administrator if necessary. Clearing npm's cache can force another source retrieval.
* For engine errors, check connectivity, free space, permissions and file locks. Retry after setup or import interruption. Under `%LOCALAPPDATA%` on Windows or `~/Library/Caches` on macOS, shared engines live in `Pal/runtimes/godot/4.8-stable/<platform>`. Close apps using a rejected entry and remove only the identified invalid executable or bundle before retrying. Leave other versions and application data intact.
* On macOS, GitPal uses the shared runtime even if you have the Godot editor installed. Verified legacy PeekPal engines can be copied without changing the original. Older PeekPal releases still use their own cache and may download separately.
* Imports live under `GodotPal/imports` by source location, engine, platform and content. A new npm path may require a fresh import. For viewer errors check display support and `Godot/app_userdata/GitPal/logs` under %APPDATA% or ~/Library/Application Support. GitPal keeps window records under `GitPal/windows` in the local cache. Dead sessions can be relaunched.
