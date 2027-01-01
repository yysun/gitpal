# VS Code theme mapping

## Summary

Added a pure color adapter, [mapping guide](../../../../../docs/theme-mapping.md) and focused tests. The adapter returns only mapped colors and affected collections. No UI, file import, stored preference or phase 1 default changed.

## Verification

Godot 4.8 headless passed synthetic cases and two local palettes. Merging the installed VS, Plus and Modern colors in base-first order for test inputs produced 152 dark and 166 light source keys. Dark Modern mapped 41 overrides and Light Modern mapped 44, including derived collections. All 52 source identifiers were present in the [VS Code reference](https://code.visualstudio.com/api/references/theme-color).

- AR risk: low — isolated reversible adapter. AR review round: 1; reviewer: not applicable. AR passed: no blocking architecture flaws
- SA risk: low — partial palettes, explicit transparency and mutable collection isolation. SA review round: 1; reviewer: new. SA passed: no blocking scenario gaps
- CR risk: low — reviewed fe94ebb against 81cd68b, including malformed inputs, priority, graph holes and diff prefixes. No UI callers or new dependencies. CR review round: 1; reviewer: not applicable. CR passed: no major findings
- VR risk: low — 49 scalar colors, two collections and 39 native settings accounted for. VR review round: 1; reviewer: not applicable. VR passed: all acceptance criteria complete

## Notes

Theme application, visual contrast and inheritance handling are outside this phase. The user deferred full-suite testing until all phases are complete.
