import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const t = JSON.parse(readFileSync(resolve(root, 'design/tokens.json'), 'utf8'));

if (!t || typeof t.color !== 'object' || Array.isArray(t.color) || t.color === null) {
  throw new Error('Invalid tokens.json: missing color object');
}
if (typeof t.hud !== 'object' || Array.isArray(t.hud) || t.hud === null) {
  throw new Error('Invalid tokens.json: missing hud object');
}

const HEX_RE = /^#[0-9a-fA-F]{6}$/;

const rgb = (name, hex) => {
  if (typeof hex !== 'string' || !HEX_RE.test(hex)) {
    throw new Error(`Invalid hex color for token "${name}": ${String(hex)}`);
  }
  const h = hex.slice(1);
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
};

let lua = 'MtaSpeedoTheme = {\n    color = {\n';
for (const [k, v] of Object.entries(t.color)) {
  lua += `        ${k} = { ${rgb(k, v).join(', ')} },\n`;
}
lua += '    },\n    hud = {\n';
for (const [k, v] of Object.entries(t.hud)) {
  if (typeof v !== 'number' || !Number.isFinite(v)) {
    throw new Error(`Invalid numeric hud metric "${k}": ${String(v)}`);
  }
  lua += `        ${k} = ${v},\n`;
}
lua += '    },\n}\n\n';
lua += `function MtaSpeedoTheme.rgba(name, alpha)
    local c = MtaSpeedoTheme.color[name] or MtaSpeedoTheme.color.ink
    return tocolor(c[1], c[2], c[3], alpha or 255)
end
`;
writeFileSync(resolve(root, 'client/theme.lua'), lua);
console.log('tokens: ok');
