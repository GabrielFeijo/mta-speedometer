# Design System — "Garage Night" (`mta_speedometer`)

Automotive telemetry cluster sharing the exact visual language of `mta_racing`: matte graphite surfaces, warm bone typography, sticker red (`#D9482F`), and brass (`#C8A455`).

## Core Principles
1. **100% vector & DX.** No blurry raster PNG dials or needles. All icons are rendered at runtime via `svgCreate` (`assets/icons/*.svg`) and composed with 1px-bordered DX panels.
2. **Single primary accent.** `signal` (`#D9482F`) is used strictly for redline/shift zone, reverse gear (`R`), engine-off alert, handbrake, and unfastened seatbelt warning.
3. **Brass for active drive value.** `brass` (`#C8A455`) highlights active forward gear (`1–6`), power-band RPM cells, odometer mileage, and active lights/nitro.
4. **Split tabular speed readout.** Leading zeros (`0` in `048`) render in muted `inkFaint` (`#6B695F`) while active digits render in high-contrast `ink` (`#ECE8DC`).
5. **Spatial harmony.** Anchored at bottom-right (`24px` margin, `252×148px` at `1080p`), leaving the bottom-center completely clear for `mta_racing`'s race HUD.

## Tokens
Single source of truth: [`design/tokens.json`](design/tokens.json). After editing, run:

```bash
node design/build-tokens.mjs
```

Generates [`client/theme.lua`](client/theme.lua) (`MtaSpeedoTheme`). **Do not edit `client/theme.lua` manually.**

| Token | Hex | Cluster Role |
| :--- | :--- | :--- |
| `bg0` / `bg1` / `bg2` | `#0F1012` `#16171A` `#1E2024` | Main housing, inactive slot, recessed gear box & active slot |
| `line` / `lineStrong` | `#2C2E33` `#3D4046` | 1px borders and chassis wheel bridges |
| `ink` / `inkDim` / `inkFaint` | `#ECE8DC` `#A29F94` `#6B695F` | Active digits, labels, leading zeros & off icons |
| `signal` / `signalDeep` | `#D9482F` `#8E2F20` | Redline RPM, Reverse (`R`), alerts, critical fuel/engine |
| `brass` | `#C8A455` | Forward gears, power-band RPM, odometer, NOS, lights |
| `ok` / `warn` | `#7FA37A` `#D49B3F` | Healthy meters, active turn signals, mid-wear warnings |

## Typography
| Font | File | Usage |
| :--- | :--- | :--- |
| **Barlow Condensed SemiBold** | `assets/fonts/display.ttf` | 3-digit speed readout and single-character gear box |
| **Barlow Condensed Medium** | `assets/fonts/display-medium.ttf` | Multi-character mode badges (`FLT`, `FWD`, `REV`, `GND`, `HOV`, `OFF`) |
| **Inter Tight** | `assets/fonts/ui.ttf` | Meter labels (`Comb.`, `Motor`, `Nitro`) and engine-off notice |
| **JetBrains Mono** | `assets/fonts/mono.ttf` | Numeric RPM (`4850 RPM`), odometer (`KM`), and percentages |
