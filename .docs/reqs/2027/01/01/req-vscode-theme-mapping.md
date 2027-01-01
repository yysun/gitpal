# VS Code theme mapping

Phase 2 compares GitPal's centralized defaults with VS Code workbench color identifiers. Establish the mapping before adding theme state.

- [x] Document which roles correspond directly, which use related roles and which remain GitPal-specific. Account for all phase 1 tokens.
- [x] Map a resolved VS Code colors dictionary to GitPal color overrides. Honor exact key spelling, direct before related colors, and all four VS Code hex lengths including alpha. Ignore malformed values and unknown keys.
- [x] Preserve graph lane ordering and diff prefixes, native values where no mapping applies and the underlying default constants across independent calls.
- [x] Verify light, dark, partial and invalid inputs without changing any visible UI or stored state.

No theme engine, contrast correction, file parsing, inheritance resolution, settings, switching or import UI. No superseded records, living doc changes or open decisions. Keep the earlier import drafts separate.
