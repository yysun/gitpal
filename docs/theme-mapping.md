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

Related colors are approximations. For example, a theme may use a non-blue modified-line gutter. Mapping preserves the supplied value. It does not ensure two accents remain distinct or that text has enough contrast on every surface. Check those combinations when building the theme engine, especially for partial light themes.

## Collections and native values

- `scmGraph.foreground1` through `scmGraph.foreground5` map by position to the first five of eight graph lanes. Missing entries retain their positions. Lanes six through eight keep GitPal's colors.
- Mapped additions, removals and hunk backgrounds also update the corresponding `+`, `-` and `@` entries in `DIFF_LINE_BACKGROUNDS`.
- The adapter copies a collection only when it has an override. Other entries use native defaults. Each call is independent.
- The remaining 39 tokens are GitPal's type sizes, scaling, radii, shadow geometry, tints and opacity values. Workbench color settings cannot change them.

## Focused verification

Run `godot --headless --path app --script ../test/theme_mapping.gd`. To check real palettes, append `--` and the paths of JSON files containing resolved color dictionaries with editor foreground and background values. Do not pass extension manifests or whole theme files.
