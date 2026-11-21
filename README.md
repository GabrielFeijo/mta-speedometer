# ⏱️ MTA Garage Night Speedometer (`mta_speedometer`)

> Cluster automotivo digital 100% vetorial/DX para **MTA:SA Roleplay**, projetado no design system **"Garage Night"** do `mta_racing`, com tacômetro linear de 18 células, telemetria de combustível/motor/nitro, integridade individual dos 4 pneus, modo compacto automático para bicicletas e compatibilidade completa de exports.

[![MTA:SA](https://img.shields.io/badge/MTA%3ASA-%3E%3D1.5.9-1E2024?style=flat)](https://multitheftauto.com/)
[![Lua](https://img.shields.io/badge/Lua-Client_DX_%2B_SVG-2C2D72?logo=lua&logoColor=white)](https://www.lua.org/)
[![Design System](https://img.shields.io/badge/Design_System-Garage_Night-D9482F)](DESIGN.md)

---

## 📸 Preview do Cluster

![Preview dos 3 estados do mta_speedometer](docs/images/cluster_preview.png)

---

## 🎯 Destaques

- **100% Vetorial & DX (Zero PNGs borrados)**: todos os ícones automotivos (`assets/icons/*.svg`) são renderizados em tempo real via `svgCreate` e combinados com painéis planos de borda `1px` e escala automática por resolução (`0.80..1.30`).
- **Tacômetro Linear de 18 Células + Alerta de Motor**: barra superior progressiva (`ink` → `brass` na faixa de torque → `signal` `#D9482F` no redline). Quando o motor está desligado, exibe o aviso direto `MOTOR DESLIGADO · [J] LIGAR`.
- **Velocidade Tabular Bicolor & Caixa de Marcha**: leitura de 3 dígitos com zeros à esquerda atenuados (`inkFaint`), marcha atual em destaque (`R` em `signal`, `N` em `inkDim`, `1..6` em `brass`), hodômetro em tempo real (`KM`) e mini-diagrama chassi das **4 rodas** (indica pneu furado/estourado).
- **Medidores de Telemetria (`Comb.`, `Motor` e `Nitro`)**: barras finas de `3px` sincronizadas com `veh:fuel` (`spc_fuel2`/`spc_gasolina2`), saúde real do motor (`250..1000`) e nível de NOS (`slot 8`, exibido automaticamente somente quando instalado).
- **Trilho Inferior de Status**: 8 células vetoriais para **Seta Esq (`◄`)**, **Cinto (`veh:ov` / `[X]`)**, **Motor (`[J]`)**, **Farol (`[L]`)**, **Trava (`[K]`)**, **Freio de Mão (`(P)`)**, **Janela (`/janela`)** e **Seta Dir (`►`)**.
- **Modo Compacto Automático para Bicicletas**: em `BMX`, `Bike` e `Mountain Bike`, o cluster se reduz automaticamente para exibir apenas velocidade, barra de cadência e distância percorrida.

---

## ⌨️ Comandos, Atalhos e Exports

| Comando / Tecla | Contexto | Ação |
| :--- | :--- | :--- |
| `/janela` | Motorista | Abre ou fecha todos os vidros do veículo (com efeito sonoro 3D) |
| `/speedo` | Geral | Alterna manualmente a exibição do velocímetro |
| `J` / `L` / `K` / `X` | Veículo (`spc_km`) | Motor (`J`), faróis (`L`), trava (`K`) e cinto de segurança (`X`) |
| `,` / `.` | Veículo (`spc_km`) | Seta esquerda (`,`) e seta direita (`.`) |

### Exports Client ([`meta.xml`](meta.xml))

- `getVehicleSpeed([vehicle])` → velocidade atual em `km/h`
- `getVehicleRPM([vehicle])` → rotação atual suavizada (`0..9000`)
- `showSpeedo()` / `hideSpeedo()` / `setSpeedoVisible(state)` → controle de visibilidade para cutscenes e painéis

---

## 📦 Estrutura do Projeto

```text
mta_speedometer/
├── assets/
│   ├── fonts/                 # Barlow Condensed, Inter Tight e JetBrains Mono (OFL)
│   ├── icons/                 # 8 ícones automotivos SVG vetoriais (24x24)
│   └── sounds/                # Som 3D de acionamento dos vidros (window.mp3)
├── client/
│   ├── theme.lua              # Paleta RGB gerada por design/build-tokens.mjs
│   ├── ui_kit.lua             # Primitivos DX (escala, easing, painel, medidor, tacômetro)
│   ├── fonts.lua              # Carregador de fontes locais com fallback para mta_racing
│   ├── icons.lua              # Cache de texturas SVG via svgCreate
│   ├── telemetry.lua          # Coletor de velocidade, RPM, combustível, pneus, cinto e exports
│   ├── hud.lua                # Renderizador do cluster completo e modo compacto
│   └── commands.lua           # Comandos /janela e /speedo
├── design/
│   ├── tokens.json            # Fonte única de cores e métricas do cluster
│   └── build-tokens.mjs       # Gerador de client/theme.lua
├── docs/images/               # Imagem de preview do README (fora do meta.xml)
├── config.lua                 # Configurações gerais, limiares e chaves elementData
├── meta.xml                   # Manifesto do resource e exports client
├── DESIGN.md                  # Especificação visual Garage Night (EN)
└── AGENTS.md                  # Guia técnico para agentes de código (EN)
```

---

## 🚀 Ativação no Servidor MTA

Para substituir o `velocimetro` antigo pelo novo `mta_speedometer`, execute no console do servidor:

```text
refresh
stop velocimetro
start mta_speedometer
```

---

Desenvolvido por **Gabriel Feijó**.
