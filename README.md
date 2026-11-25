# ⏱️ MTA Garage Night Speedometer (`mta_speedometer`)

> Cluster automotivo, aeronáutico e náutico digital 100% vetorial/DX para **MTA:SA Roleplay**, projetado no design system **"Garage Night"** com fontes locais autocontidas, tacômetro linear de 18 células, ciclo de renderização sob demanda (0% de CPU a pé), sincronização multiplayer de vidros e compatibilidade completa de exports.

[![MTA:SA](https://img.shields.io/badge/MTA%3ASA-%3E%3D1.5.9-1E2024?style=flat)](https://multitheftauto.com/)
[![Lua](https://img.shields.io/badge/Lua-Server_%2B_Client_DX_%2B_SVG-2C2D72?logo=lua&logoColor=white)](https://www.lua.org/)
[![Design System](https://img.shields.io/badge/Design_System-Garage_Night-D9482F)](DESIGN.md)

---

## 📸 Preview e Demonstração em Vídeo

[![Demonstração em Vídeo no YouTube](https://img.youtube.com/vi/B-PKwxB6CU4/maxresdefault.jpg)](https://youtu.be/B-PKwxB6CU4)

> **[Clique aqui para assistir à demonstração completa no YouTube](https://youtu.be/B-PKwxB6CU4)**

![Preview dos 6 estados do mta_speedometer](docs/images/cluster-preview.png)

---

## 🎯 Destaques

- **100% Vetorial, Autocontido & Responsivo**: fontes locais (`Barlow Condensed`, `Inter Tight`, `JetBrains Mono`) sem dependências externas e ícones `assets/icons/*.svg` renderizados via `svgCreate` com reconstrução automática em troca de resolução ou `onClientRestore`.
- **Zero CPU a Pé (`onClientRender` Sob Demanda)**: o renderer é conectado somente quando o jogador entra em um veículo e desconectado automaticamente após a animação de saída/ocultação, sem listeners globais de telemetria/destruição em `root` (`onClientElementDataChange` e `onClientElementDestroy` escopados apenas no veículo ativo e `localPlayer`).
- **Tacômetro Linear de 18 Células + Alerta de Motor**: barra progressiva (`ink` → `brass` na faixa de torque → `signal` `#D9482F` no redline), leitura exclusiva dos controles do motorista, suporte correto à marcha ré e aviso `MOTOR DESLIGADO · [J] LIGAR`.
- **Velocidade Tabular Bicolor & Caixa de Modo/Marcha**: leitura de 3 dígitos com zeros à esquerda atenuados (`inkFaint`), marcha/modo em destaque (`R`/`REV` em `signal`, `N`/`GND`/`OFF` em `inkDim`, `1..6`/`HOV`/`FWD`/`DN` em `brass`, `FLT`/`UP` em `ok`) e hodômetro sem dupla contagem com o servidor.
- **Layouts Adaptativos para Todos os Veículos do GTA:SA**:
  - **Carros, Caminhões e Monster Trucks (`auto`)**: diagrama chassi de **4 rodas** (`FL, RL, FR, RR`) e trilho inferior de 8 slots (ou 7 slots em modelos abertos).
  - **Motos (`moto`) e Quadriciclos (`quad`)**: diagrama vertical de **2 rodas em linha** nas motos e trilho inferior enxuto de **6 slots úteis**.
  - **Helicópteros e Aviões (`air`)**: tacômetro de rotor/turbina (`0000 ROT`), modo de voo (`GND`, `HOV`, `FLT`) ou trem de pouso retrátil (`DN`/`UP`), **proa magnética**, **altímetro**, **variômetro vetorial** e trilho com Cinto (`[X]`).
  - **Embarcações (`boat`)**: caixa de propulsão naval (`N`, `FWD`, `REV`), velocidade em **`KM/H` e nós náuticos (`KT`)**, proa (`000°`) e distância navegada.
  - **Bicicletas (`bicycle`)**: modo compacto automático (`188×62px`) em `BMX`, `Bike` e `Mountain Bike`.
- **Sincronização Multiplayer de `/janela`**: controle autoritativo server-side com anti-spam, persistência no stream-in e áudio 3D anexado ao veículo para todos os jogadores próximos.

---

## ⌨️ Comandos, Atalhos e Exports

| Comando / Tecla | Contexto | Ação |
| :--- | :--- | :--- |
| `/janela` | Motorista | Abre ou fecha os vidros para todos os jogadores próximos com som 3D |
| `/speedo` | Geral | Alterna manualmente a exibição do velocímetro |
| `J` / `L` / `K` / `X` | Veículo (`script_km`) | Motor (`J`), faróis (`L`), trava (`K`) e cinto de segurança (`X`) |
| `,` / `.` | Veículo (`script_km`) | Seta esquerda (`,`) e seta direita (`.`) |

### Exports Client ([`meta.xml`](meta.xml))

- `getVehicleSpeed([vehicle])` → velocidade atual em `km/h`
- `getVehicleRPM([vehicle])` → rotação atual (`0..9000`, sem efeitos colaterais para veículos externos)
- `showSpeedo()` / `hideSpeedo()` / `setSpeedoVisible(state)` → controle de visibilidade para cutscenes e painéis

---

## 📦 Estrutura do Projeto

```text
mta_speedometer/
├── assets/
│   ├── fonts/                 # Barlow Condensed, Inter Tight e JetBrains Mono (OFL)
│   ├── icons/                 # 9 ícones automotivos SVG vetoriais (24x24)
│   └── sounds/                # Som 3D de acionamento dos vidros (window.mp3)
├── client/
│   ├── theme.lua              # Paleta RGB gerada por design/build-tokens.mjs
│   ├── ui-kit.lua             # Primitivos DX, cache de escala e detecção de resolução
│   ├── fonts.lua              # Carregador local de fontes com rebuild dinâmico
│   ├── icons.lua              # Cache de texturas SVG via svgCreate + onClientRestore
│   ├── vehicle-profile.lua    # Classificador de perfis veiculares e badges de marcha/modo
│   ├── rpm-engine.lua         # Curva de RPM isolada por veículo e leitura de controles do motorista
│   ├── telemetry.lua          # Coletor scoped por evento, hodômetro sincronizado e exports
│   ├── hud-formatters.lua     # Formatadores e cache de métricas de texto
│   ├── hud-widgets.lua        # Seções DX reutilizáveis (tacômetro, diagramas, medidores, rail)
│   ├── hud.lua                # Compositor do cluster, ciclo sob demanda e exports de visibilidade
│   └── commands.lua           # Comandos /janela, /speedo e sincronização de stream-in
├── server/
│   └── window-sync.lua        # Validação autoritativa e sincronização 3D de /janela
├── design/
│   ├── tokens.json            # Fonte única de cores, escala e fade
│   ├── build-tokens.mjs       # Gerador de client/theme.lua
│   └── verify-resource.mjs    # Verificador automatizado de integridade do resource
├── docs/images/               # Imagem de preview do README (fora do meta.xml)
├── config.lua                 # Configurações compartilhadas, perfis, limiares e chaves elementData
├── meta.xml                   # Manifesto do resource e exports client
├── DESIGN.md                  # Especificação visual Garage Night (EN)
└── AGENTS.md                  # Guia técnico para agentes de código (EN)
```

---

## 🚀 Ativação e Verificação

Para validar localmente antes de subir no servidor:

```bash
node design/build-tokens.mjs && node design/verify-resource.mjs
```

No console do servidor MTA:SA:

```text
refresh
restart mta_speedometer
```

---

Desenvolvido por **Gabriel Feijó**.
