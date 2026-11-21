# AGENTS.md — Agentic Guide for `mta_speedometer`

Operational rules and design system constraints for coding agents working in this MTA:SA resource.

## Architecture

| File | Role |
| :--- | :--- |
| `config.lua` | Shared configuration: offsets, RPM curves, thresholds, `elementData` keys, vehicle classification |
| `design/tokens.json` | Single source of truth for "Garage Night" colors and HUD scale metrics |
| `design/build-tokens.mjs` | Generates `client/theme.lua` from `design/tokens.json` |
| `client/theme.lua` | Generated RGB color table (`MtaSpeedoTheme`) — **never edit manually** |
| `client/ui_kit.lua` | Resolution scaling, `easeOutCubic`, `panel`, `label`, `meter`, and `rpmStrip` |
| `client/fonts.lua` | Local OFL font loader (`Barlow Condensed`, `Inter Tight`, `JetBrains Mono`) with fallbacks |
| `client/icons.lua` | Vector SVG texture loader (`svgCreate` from `assets/icons/*.svg`) |
| `client/telemetry.lua` | Frame-rate independent RPM/speed/odometer sampler and client exports |
| `client/hud.lua` | Full motorized cluster + automatic compact bicycle cluster renderer |
| `client/commands.lua` | `/janela` window toggle, `/speedo` visibility toggle, and legacy sound event |

---

## Mandatory Design & Code Rules

1. **Token pipeline**: edit `design/tokens.json` and run `node design/build-tokens.mjs` to update `client/theme.lua`.
2. **Vector-only assets**: keep all status icons as clean `#FFFFFF` SVGs in `assets/icons/*.svg` (`24×24` viewBox) tinted via `MtaSpeedoUi.color`. Do not add raster PNG gauges.
3. **No comments in code files**: keep `.lua`, `.mjs`, and `.svg` code files free of inline comments (only `config.lua` retains admin option descriptions).
4. **Script load order in `meta.xml`**: `config.lua` -> `client/theme.lua` -> `client/ui_kit.lua` -> `client/fonts.lua` -> `client/icons.lua` -> `client/telemetry.lua` -> `client/hud.lua` -> `client/commands.lua`.
5. **Backwards-compatible exports**: always preserve `getVehicleSpeed`, `getVehicleRPM`, `showSpeedo`, `hideSpeedo`, and `setSpeedoVisible` in `meta.xml`.
6. **Manifest hygiene**: never add `README.md`, `DESIGN.md`, `AGENTS.md`, `docs/*`, or `design/*` to `meta.xml`.

## Verification Checklist
1. Run `node design/build-tokens.mjs`.
2. Verify every `<script>` and `<file>` in `meta.xml` exists on disk.
3. Check Lua block/bracket balance across `client/*.lua` and `config.lua`.
4. Render all `assets/icons/*.svg` with `@resvg/resvg-js` to ensure well-formed XML.
