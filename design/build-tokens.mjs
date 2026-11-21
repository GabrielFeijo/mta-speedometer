import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const t = JSON.parse(readFileSync(resolve(root, 'design/tokens.json'), 'utf8'));

const rgb = (hex) => {
  const h = hex.replace('#', '');
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
};

let lua = 'MtaSpeedoTheme = {\n    color = {\n';
for (const [k, v] of Object.entries(t.color)) lua += `        ${k} = { ${rgb(v).join(', ')} },\n`;
lua += '    },\n    hud = {\n';
for (const [k, v] of Object.entries(t.hud)) lua += `        ${k} = ${v},\n`;
lua += '    },\n}\n\n';
lua += `function MtaSpeedoTheme.rgba(name, alpha)
    local c = MtaSpeedoTheme.color[name] or MtaSpeedoTheme.color.ink
    return tocolor(c[1], c[2], c[3], alpha or 255)
end
`;
writeFileSync(resolve(root, 'client/theme.lua'), lua);
console.log('tokens: ok');
