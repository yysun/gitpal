# GitPal

Open a read-only snapshot of a Git worktree. The title shows the GitPal version, branch or detached HEAD and worktree root. Select text in Recent commits (up to 100) or Changes (Git status codes). Close and reopen to refresh. Submodule changes are excluded and files using clean filters may appear modified because GitPal disables those helpers.

## Launch

Target platforms are Windows x64 and macOS Intel or Apple Silicon. Use native Node.js 22 or newer, npm with npx (tested locally with Node 26 and npm 11), Git on PATH and a graphical desktop. No separate Godot installation or account is needed.

These commands require the GitHub repository and corresponding tags to be available. Run from anywhere inside the worktree. Quote the entire specifier.

```sh
# Latest stable GitHub semver tag
npx "github:yysun/gitpal#semver:*"

# Exact release, once tagged
npx "github:yysun/gitpal#1.0.0"

# Development from the default branch
npx "github:yysun/gitpal"
```

Until published, run `npm ci` in the source checkout, then run `node "/absolute/path/to/gitpal/bin/gitpal.mjs"` from the target worktree. Use a trusted Node/npm environment and trusted Git installation. npm runs before GitPal and can use local configuration and executable search paths. Only approve the npx install prompt for the expected source. A missing tag should fail. Check the spelling and available tags rather than silently switching to development.

On first use allow GitHub access for npm source retrieval and potentially a large official Godot 4.8-stable download. GodotPal verifies the engine and imports a private project copy. Another launch can wait for setup. Repeating the command requests focus for the existing worktree window. Close that window before switching versions. Different linked worktrees can stay open together.

## Recovery

* Before the GitPal banner, check `node -v`, `npm -v`, `git --version`, npm execution policy, proxy and GitHub permissions. Check tags with `git ls-remote --tags https://github.com/yysun/gitpal`. Resolve npm errors with your administrator if necessary. Clearing npm's cache can force another source retrieval.
* For engine errors, check connectivity, free space, permissions and file locks. Retry after setup or import interruption. Under `%LOCALAPPDATA%` on Windows or `~/Library/Caches` on macOS, shared engines live in `Pal/runtimes/godot/4.8-stable/<platform>`. Close apps using a rejected entry and remove only the identified invalid executable or bundle before retrying. Leave other versions and application data intact.
* A compatible signed Godot.app in /Applications or ~/Applications can be used directly. Verified legacy PeekPal engines can be copied without changing the original. Older PeekPal releases still use their own cache and may download separately.
* Imports live under `GodotPal/imports` by source location, engine, platform and content. A new npm path may require a fresh import. For viewer errors check display support and `Godot/app_userdata/GitPal/logs` under %APPDATA% or ~/Library/Application Support. GitPal keeps window records under `GitPal/windows` in the local cache. Dead sessions can be relaunched.

Godot is distributed separately under its [license and notices](https://godotengine.org/license/).
