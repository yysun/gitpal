# VS Code theme import

Phase 4 lets GitPal users bring in a local color theme without installing VS Code. Phases 1–3 already provide tokens, mapping, selection, persistence and reset.

- [x] From Theme choose a local JSON or JSONC color theme. Support comments, trailing commas, optional name with filename fallback, inherited colors from plain same-folder theme files and child precedence. Apply recognized colors immediately, show the name and keep built-in reset available.
- [x] Use the existing contrast and partial-palette rules. Preserve open content, selections, zoom, draft and repository state. Persist only the current choice and known colors across launches without needing the source.
- [x] Cancel or failure leaves the previous active and saved choice intact. Give actionable errors for unreadable, invalid, unsafe, oversized or unsupported inputs. Read bounded local data only, reject links and cycles, never execute extensions or change VS Code settings.
- [x] Document usage and limits, run the full project suite with Godot enabled and verify both Modern palettes and live import behavior.

- [x] Remove GitPal Light as requested during verification. GitPal Original is the only built-in. Previously saved built-in Light falls back to Original. Light-colored VS Code imports remain supported.

No marketplace, theme library, sync, grammar or browser styling. No superseded documents or open decisions. Update docs/theme-mapping.md. Keep advanced instructions out of the README per AGENTS.md.
