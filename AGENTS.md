# AGENTS.md — Agentic Guide for `mta_speedometer`

Operational rules and design system constraints for coding agents working in this MTA:SA resource.

## Architecture

| File | Role |
| :--- | :--- |
| `config.lua` | Shared configuration: offsets, RPM curves, thresholds, `elementData` keys, player visibility flags, vehicle classification |
| `design/tokens.json` | Single source of truth for "Garage Night" colors and scale/fade metrics |
| `design/build-tokens.mjs` | Generates `client/theme.lua` from `design/tokens.json` |
| `design/verify-resource.mjs` | Automated verifier for tokens, manifest, `kebab-case`, comments, XML/SVG, and Lua syntax balance |
| `server/window-sync.lua` | Authoritative server-side `/janela` validation, `elementData` sync, and 3D proximity audio trigger |
| `client/theme.lua` | Generated RGB color table (`MtaSpeedoTheme`) — **never edit manually** |
| `client/ui-kit.lua` | Dynamic resolution scaling (`syncResolution`), `easeOutCubic`, `panel`, `label`, `meter`, and `rpmStrip` |
| `client/fonts.lua` | Self-contained local OFL font loader (`Barlow Condensed`, `Inter Tight`, `JetBrains Mono`) with rebuild on resolution change |
| `client/icons.lua` | Vector SVG texture loader (`svgCreate` from `assets/icons/*.svg`) with `onClientRestore` recovery |
| `client/vehicle-profile.lua` | Pure vehicle category classifier (`auto`, `moto`, `quad`, `air`, `boat`, `bicycle`) and gear/mode badge resolver |
| `client/rpm-engine.lua` | Per-vehicle RPM curve, driver-only control reader, shift learning, and pure `estimate` helper for exports |
| `client/telemetry.lua` | Scoped `elementData` listeners (`localPlayer` and `activeVehicle`), session odometer, mechanical sampler, and speed/RPM exports |
| `client/hud-formatters.lua` | Memoized text/width formatters and percentage lookup table |
| `client/hud-widgets.lua` | Reusable DX cluster sections (tachometer, split speed, wheel chassis, variometer, meters, status rail) |
| `client/hud.lua` | Event-driven `onClientRender` lifecycle (0% CPU on foot), compact/full cluster compositor, and visibility exports |
| `client/commands.lua` | `/janela` client trigger + stream-in/sync window applicator + `/speedo` toggle |

---

## Mandatory Design & Code Rules

1. **Token pipeline**: edit `design/tokens.json` and run `node design/build-tokens.mjs` to update `client/theme.lua`.
2. **Vector-only assets**: keep all status icons as clean `#FFFFFF` SVGs in `assets/icons/*.svg` (`24×24` viewBox) tinted via `MtaSpeedoUi.color`. Do not add raster PNG gauges.
3. **No comments in code files**: keep `.lua`, `.mjs`, and `.svg` code files free of inline comments (only `config.lua` retains admin option descriptions).
4. **File naming (`kebab-case`)**: use `kebab-case` for all non-reserved files and directories (only `meta.xml`, `README.md`, `DESIGN.md`, and `AGENTS.md` keep canonical names).
5. **Script load order in `meta.xml`**: `config.lua` -> `server/window-sync.lua` -> `client/theme.lua` -> `client/ui-kit.lua` -> `client/fonts.lua` -> `client/icons.lua` -> `client/vehicle-profile.lua` -> `client/rpm-engine.lua` -> `client/telemetry.lua` -> `client/hud-formatters.lua` -> `client/hud-widgets.lua` -> `client/hud.lua` -> `client/commands.lua`.
6. **Backwards-compatible exports**: always preserve `getVehicleSpeed`, `getVehicleRPM`, `showSpeedo`, `hideSpeedo`, and `setSpeedoVisible` in `meta.xml`.
7. **Manifest hygiene**: never add `README.md`, `DESIGN.md`, `AGENTS.md`, `docs/*`, `design/*`, or `assets/fonts/ofl-*.txt` to `meta.xml`.

## Verification Checklist
1. Run `node design/build-tokens.mjs && node design/verify-resource.mjs`.
2. Confirm `verify-resource.mjs` exits with `0` across all 7 checks (tokens, manifest/exports, `kebab-case`, zero comments, XML/SVG integrity, and Lua block/bracket balance).
