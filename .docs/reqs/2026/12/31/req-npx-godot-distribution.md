# GitPal distribution from GitHub and Godot reuse with PeekPal

Story `npx-godot-distribution` · 2026-12-31 · Requirements

## Problem and outcome

A developer in Codex or a terminal wants one command to open GitPal on the current Git worktree. Installing a second Pal application should avoid another download of the same Godot release. Each application must remain usable when the other is absent, updated, removed or interrupted during setup.

Use `github:yysun/godotpal#1.0.0` for the shared runtime. Distribute GitPal source through GitHub using a private Node package with a single launcher. Target native Windows x64 and macOS on Intel and Apple Silicon. Users need Git, Node.js and npm with npx. First retrieval requires access to GitHub. GitPal requires no npm publication, application binary release, compiler, manual Godot installation, background service, PeekPal installation or agent account. Local Godot resource import is expected.

## Acceptance criteria

### Release selection and launch

- [ ] On each supported platform, running `npx "github:yysun/gitpal#semver:*"` from an unrelated repository opens a usable GitPal window on that worktree using the latest matching stable GitHub tag. The running version is identifiable.
- [ ] An exact tag such as `npx "github:yysun/gitpal#1.0.0"` selects that release when available. The unqualified `npx "github:yysun/gitpal"` is documented as the development command. Missing tags never silently select development code.
- [ ] Launch instructions cover prerequisites, supported versions, first-use prompts, downloads and recovery when npm cannot retrieve or run the package. Distinguish npm policy or connectivity failures before launcher startup from engine setup failures.
- [ ] Launch from a nested directory, path with spaces or Unicode, or linked worktree resolves the caller's actual worktree root. A detached HEAD is identified correctly. An unborn branch opens with empty history and working-tree status.
- [ ] Once the launcher starts, missing Git, unsupported platforms and directories outside a worktree produce actionable failures before engine provisioning. A failed viewer startup cannot be reported as a successful launch.
- [ ] Concurrent or repeated launches for the same physical worktree focus one GitPal window. Different worktrees of the same repository can open independently alongside PeekPal. A stale window record cannot prevent relaunch. If the running version differs from the requested version, explain how to reopen at the requested version.
- [ ] Only GitPal's packaged Godot project runs. The inspected repository supplies data only, even when it contains a Godot project, executable names matching tools or local Node dependencies. Launch leaves the worktree, Git state and installed package contents unchanged.

### Runtime identity and compatibility

- [ ] With no compatible installation, GitPal obtains the official standard Godot editor-capable release, initially `4.8-stable`, for the supported OS and architecture. Each release pins its engine independently. An incompatible installed version remains untouched.
- [ ] The shared per-user runtime root is `%LOCALAPPDATA%\Pal\runtimes\godot` on Windows and `~/Library/Caches/Pal/runtimes/godot` on macOS. Each entry is distinguished by exact release, platform and architecture. Different versions coexist across upgrades and downgrades.
- [ ] Before use, each launcher independently verifies the engine against trusted release information. Verify downloaded archives against pinned SHA-512 digests, Windows executables against pinned SHA-256 digests, and macOS bundles for the expected Godot signing identity, signature integrity, version, compatible architecture and Gatekeeper acceptance. Cache metadata alone cannot authorize execution.
- [ ] A compatible, validated Godot installation in the system or user's macOS Applications folder can satisfy the launch without downloading or modifying it.
- [ ] With an empty shared cache and only a compatible legacy PeekPal installation, GitPal validates and copies the engine into the shared cache without downloading Godot. The original remains usable in place. Removing the legacy copy afterward leaves GitPal functional.
- [ ] With both launchers supporting the shared cache, either application can install first. The second launches with the same verified engine and zero additional engine downloads. Both can run simultaneously without requiring the other application's files, settings or processes.
- [ ] Sharing is limited to verified engines and installation coordination. Imports, logs, application locks, windows, settings, history and agent data remain separate. Clearing either application's private cache leaves the other's runtime and data usable.

### Concurrent setup, recovery and repeat launches

- [ ] When both participating launchers start cold simultaneously for the same engine, one successful download and installation serves both. The waiting user sees progress. Each launcher validates the completed installation. Different engine versions can install independently.
- [ ] Terminating the installer during download, extraction or publication leaves no partial runtime eligible to run. A waiting or subsequent launch can recover without manually clearing a stale lock. No valid installation in use is replaced or removed.
- [ ] A mismatched archive, modified executable or invalid signature prevents execution of that candidate. Recovery identifies the affected entry and permits targeted repair without deleting unrelated versions or private application data.
- [ ] Network loss, disk exhaustion, denied access and temporary file locks lead to bounded waits and actionable errors if unresolved. Retry after recovery preserves existing valid engines and running windows.
- [ ] After closing GitPal, reopening unchanged source with a valid prepared import and engine requires neither another engine download nor another import. Changing application resources or engine identity invalidates incompatible imports. Simultaneous launches in different worktrees never consume incomplete imports.
- [ ] Interrupted or failed resource import leaves the engine reusable. Retry prepares the affected application again. Clearing npm's cache may require source retrieval but leaves the shared runtime reusable. Clearing the runtime cache allows verified reprovisioning without losing application settings.

## Compatibility boundary and evidence

PeekPal at `35d1524` resolves its own cache in `app/scripts/runtime.mjs`. Legacy candidates are `%LOCALAPPDATA%\PeekPal\Godot_v4.8-stable_win64.exe` and `~/Library/Caches/PeekPal/4.8-{arm64,x86_64}/Godot.app`. Its workspace launch lock does not coordinate shared engine installation.

GitPal can adopt a legacy installation independently. Reverse reuse and a single concurrent download require a separately coordinated PeekPal release. Until verified with both participating applications, those criteria remain open. A legacy PeekPal launching second may download its own engine.

Distribution evidence must cover real tagged GitHub launches on all target platforms. A local archive alone cannot establish remote tag resolution. Distinguish package downloads, engine downloads and resource imports when checking reuse.

## Non-goals and prior work

No guaranteed offline npx resolution, global Godot version changes, automatic removal of old engines, separate runtime manager, shared library extraction or PeekPal-specific session helper. No changes to the [3D navigation requirements](req-3d-navigation.md). No earlier requirements, plans or living docs are superseded.

## Blocking questions

None for defining the distribution contract. GitHub release availability and a cooperating PeekPal version are dependencies for full verification.
