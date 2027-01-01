# VS Code theme mapping

Base 81cd68bc3ea87998f261476ae45c10670ff562ce. Reversible, internal static adapter. No runtime connection to views, new dependencies or writes. Use the official VS Code Theme Color reference and installed theme samples. Full suite deferred by user.

## Phased Tasks

### 1. Map resolved workbench colors

- [x] Add app/vscode_theme.gd with an explicit mapping to app/design_tokens.gd names. Prioritize exact roles, retain alpha and avoid shared mutable output. Preserve GitPal-only layout, type and effects. Handle five VS Code graph colors across eight lanes and rebuild diff entries consistently.
- [x] Add docs/theme-mapping.md explaining coverage, ordering, remaining native roles and phase boundaries. Keep the mapping table authoritative in code.
- [x] Add test/theme_mapping.gd and run it headless with synthetic inputs and the installed Dark Modern and Light Modern palettes. Check token coverage, aliases, missing/invalid values, independent calls and aggregates. Compare mapping keys against the VS Code reference and confirm no UI consumers changed.

No executable UI flow or external integration in this phase. Test the pure mapping directly.

Milestone fe94ebb passed focused headless mapping, official key verification and diff checks.
