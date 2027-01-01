# Mapping VS Code colors to GitPal

[The adapter](../app/vscode_theme.gd) accepts a **resolved workbench colors object** and returns a dictionary keyed by [GitPal token names](../app/design_tokens.gd). It does not read files, apply colors to controls or persist a preference. A caller must resolve any inherited theme colors first.

## Matching rules

The `ROLES` table lists sources in priority order for each of GitPal's 49 individual colors. Keys follow the [VS Code Theme Color reference](https://code.visualstudio.com/api/references/theme-color) exactly, including case. The first valid hex value wins. Short and long RGB and RGBA are supported, including zero alpha. Invalid values fall through to the next candidate. A missing result leaves the token out of the returned dictionary.

| GitPal role | Preferred VS Code source | If absent |
| --- | --- | --- |
| Panel surface | `panel.background` | Sidebar, then editor background |
| Dropdown border | `dropdown.border` | Input, then panel border |
| Menu text | `menu.foreground` | Dropdown, then general foreground |
| Branch accent | `gitDecoration.addedResourceForeground` | Green chart color, then added-line gutter |
| Worktree accent | `charts.blue` | Modified-line gutter |
| Diff inserted and removed lines | `diffEditor.insertedLineBackground` and `diffEditor.removedLineBackground` | Corresponding text backgrounds |
| Pressed button | `list.activeSelectionBackground` | Button background |
| Toolbar | Active title bar colors | Panel background and border, general foreground |
| Picker shadows | `widget.shadow` | Keep native colors |

Related colors are approximations. For example, a theme may use a non-blue modified-line gutter. Mapping preserves the supplied value. The theme engine handles contrast and accent separation after mapping.

## Choosing and restoring a theme

Open **•••** to access settings. **Workspace** groups repository actions, auto-fetch, reminders and shortcuts. The sidebar also lets you choose a **Background**, change the **File viewer font** and turn on **Reduced motion**. Font and auto-fetch preferences follow the launch folder. Background and motion choices apply to future launches across folders.

In **Background**, choose Earth, Alpine, a solid theme color or a local PNG, JPEG or WebP. GitPal keeps a local copy of the selected picture in its application data. Choosing another background replaces that copy. Images can be up to 8 MiB, 16 megapixels and 8,192 pixels per side.

Open **••• → Theme** to browse installed VS Code themes. Search by theme name or extension ID. Each swatch shows the editor background, text, branch and worktree colors. Hover to preview the workspace, then click to save. Press **Escape** or **Cancel** to keep your previous theme.

GitPal checks standard VS Code installations in Windows user and system program folders and the macOS `/Applications` and `~/Applications` folders each time you open the menu. It also checks `.vscode/extensions` under your home folder, or the local folder specified by `VSCODE_EXTENSIONS` if set. GitPal reads local manifests and palettes without running VS Code or extension code. It ignores syntax highlighting rules.

If a theme is missing, choose **Import VS Code theme…** and select its local `.json` or `.jsonc` file containing workbench `colors`, usually in an extension's `themes` folder. Discovery skips unsupported files and limits scans to 2,048 extension folders, 64 MiB of input and 512 results.

Comments and trailing commas are supported. Keep any files referenced by `include` in the same folder. A theme can use up to eight regular files totaling 2 MiB. Links and includes outside that folder are rejected. A child theme overrides colors from its base.

The Theme menu shows the active name or the filename if unnamed. Changes apply immediately and become the default across repositories on future launches. You can move or delete the files after import. To pick up edits, import again. Choose **GitPal Original** to restore the default. Restoring it or importing another file replaces the saved choice.

[The engine](../app/theme_engine.gd) keeps Original's exact native values. It fills sparse palettes from a light or dark base, composites translucent surfaces and adjusts foregrounds for legibility. The targets for non-original palettes are 4.5:1 for primary text on resting surfaces and 3:1 for resting picker borders. Similar branch and worktree accents fall back to green and blue.

GitPal saves the selected name and recognized colors in `user://theme.json` in Godot's application data directory. A missing or invalid preference starts with Original. Failed imports and saves leave the active palette unchanged.

## Collections and native values

- `scmGraph.foreground1` through `scmGraph.foreground5` map by position to the first five of eight graph lanes. Missing entries retain their positions. Lanes six through eight keep GitPal's colors.
- Mapped additions, removals and hunk backgrounds also update the corresponding `+`, `-` and `@` entries in `DIFF_LINE_BACKGROUNDS`.
- The adapter copies a collection only when it has an override. Other entries use native defaults. Each call is independent.
- The remaining 39 tokens are GitPal's type sizes, scaling, radii, shadow geometry, tints and opacity values. Workbench color settings cannot change them.

## Focused verification

Run `godot --headless --path app --script ../test/theme_engine.gd` and `godot --headless --path app --script ../test/theme_workspace.gd` for resolution, persistence and live switching. Both use temporary preferences.

Run `godot --headless --path app --script ../test/theme_mapping.gd`. To check real palettes, append `--` and the paths of JSON files containing resolved color dictionaries with editor foreground and background values. Do not pass extension manifests or whole theme files.
