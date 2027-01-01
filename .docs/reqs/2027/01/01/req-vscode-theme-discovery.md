# VS Code theme discovery

GitPal users can choose local VS Code themes without locating files.

- [x] Automatically discover supported built-in and extension color themes from standard stable VS Code installs on Windows and macOS. Use readable names, handle multiple contributions, duplicate installs and invalid entries, and never execute extension code. Keep reads local, bounded and inside extension folders.
- [x] Opening Theme shows a searchable, scrollable list with color swatches. Keep Original as the sole native choice and manual file import accessible even when discovery is slow, empty or fails.
- [x] Hover previews the workspace without saving. Escape, Cancel, outside dismissal or superseding the menu restores the prior theme. Click saves the chosen colors across restarts without relying on VS Code. Failed saves preserve the old choice. Preserve open work and prevent stale changes after reopening.
- [x] Document discovery and limits in docs/theme-mapping.md and verify both platforms' layouts, actual installed Windows themes and live interactions.

Scope is local stable VS Code and the existing color mapping and safe import rules. No sync, extension execution, marketplace, new dependencies or preference migration. No superseded documents. Native Mac hardware unavailable, use simulated filesystem layouts.
