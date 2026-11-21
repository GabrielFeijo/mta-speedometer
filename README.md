# ⏱️ MTA Garage Night Speedometer (`mta_speedometer`)

> Cluster automotivo, aeronáutico e náutico digital 100% vetorial/DX para **MTA:SA Roleplay**, projetado no design system **"Garage Night"** em conjunto com o `mta_racing` e o `mta_radar`, com tacômetro linear de 18 células, layouts adaptativos para todas as categorias de veículos do GTA:SA e compatibilidade completa de exports.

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
- **Velocidade Tabular Bicolor & Caixa de Modo/Marcha**: leitura de 3 dígitos com zeros à esquerda atenuados (`inkFaint`), marcha ou modo de operação em destaque (`R`/`REV` em `signal`, `N`/`GND`/`OFF` em `inkDim`, `1..6`/`HOV`/`FWD`/`DN` em `brass`, `FLT`/`UP` em `ok`) e hodômetro em tempo real (`KM`).
- **Layouts Adaptativos para Todos os Veículos do GTA:SA**:
  - **Carros, Caminhões e Monster Trucks (`auto`)**: diagrama chassi de **4 rodas** (`FL, RL, FR, RR`) e trilho inferior de 8 slots (ou 7 slots sem janela em modelos abertos como Kart, Trator, Caddy e Bandito).
  - **Motos (`moto`) e Quadriciclos (`quad`)**: diagrama vertical de **2 rodas em linha** nas motos (pneu dianteiro e traseiro) e trilho inferior enxuto de **6 slots úteis** (`◄`, Motor, Farol, Trava, Freio, `►` — sem ícones inúteis de cinto ou janela).
  - **Helicópteros e Aviões (`air`)**: tacômetro de rotor/turbina (`0000 ROT`), modo de voo (`GND`, `HOV`, `FLT`) ou trem de pouso retrátil (`DN`/`UP`), **proa magnética** (`KM/H · 045°`), **altímetro** (`ALT 0142M`), **variômetro vetorial** de subida/descida e trilho de **5 slots de aviação com Cinto de Segurança (`[X]`)**.
  - **Embarcações (`boat`)**: caixa de propulsão naval (`N`, `FWD`, `REV`), velocidade simultânea em **`KM/H` e nós náuticos (`KT`)**, proa (`000°`), distância navegada e trilho náutico de **5 slots com Cinto/Colete (`[X]`)**.
  - **Bicicletas (`bicycle`)**: modo compacto automático (`176×62px`) em `BMX`, `Bike` e `Mountain Bike` com velocidade, barra de cadência e distância percorrida.
- **Medidores de Telemetria (`Comb.`, `Motor` e `Nitro`)**: barras finas de `3px` sincronizadas via eventos com `veh:fuel` (`spc_fuel2`/`spc_gasolina2`), saúde real do motor (`250..1000`) e nível de NOS (`slot 8`, exibido automaticamente somente quando instalado).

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
│   ├── ui_kit.lua             # Primitivos DX (escala em cache, easing, painel, medidor, tacômetro)
│   ├── fonts.lua              # Carregador de fontes locais com fallback para mta_racing
│   ├── icons.lua              # Cache de texturas SVG via svgCreate
│   ├── telemetry.lua          # Coletor zero-allocation (auto, moto, quad, air, boat, bicycle) e exports
│   ├── hud.lua                # Renderizador modular do cluster adaptativo e modo compacto
│   └── commands.lua           # Comandos /janela e /speedo
├── design/
│   ├── tokens.json            # Fonte única de cores e métricas do cluster
│   └── build-tokens.mjs       # Gerador de client/theme.lua
├── docs/images/               # Imagem de preview do README (fora do meta.xml)
├── config.lua                 # Configurações gerais, perfis de veículos, limiares e chaves elementData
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
