import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const IDENT_RE = /^[A-Za-z_][A-Za-z0-9_]*$/;
const HEX_RE = /^#[0-9a-fA-F]{6}$/;
const LUA_KEYWORDS = new Set([
  'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function',
  'if', 'in', 'local', 'nil', 'not', 'or', 'repeat', 'return', 'then',
  'true', 'until', 'while',
]);

function isPlainObject(val) {
  return Boolean(val) && typeof val === 'object' && !Array.isArray(val);
}

function assertLuaKey(section, key) {
  if (!IDENT_RE.test(key) || LUA_KEYWORDS.has(key)) {
    throw new Error(`Invalid Lua identifier in tokens.json (${section}): "${String(key)}"`);
  }
}

function parseHexRgb(name, hex) {
  if (typeof hex !== 'string' || !HEX_RE.test(hex)) {
    throw new Error(`Invalid hex color for token "${name}": ${String(hex)}`);
  }
  const h = hex.slice(1);
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
}

export function renderThemeLua(tokens) {
  if (!isPlainObject(tokens) || !isPlainObject(tokens.color)) {
    throw new Error('Invalid tokens.json: missing color object');
  }
  if (!isPlainObject(tokens.hud)) {
    throw new Error('Invalid tokens.json: missing hud object');
  }

  let lua = 'MtaSpeedoTheme = {\n    color = {\n';
  for (const [k, v] of Object.entries(tokens.color)) {
    assertLuaKey('color', k);
    lua += `        ${k} = { ${parseHexRgb(k, v).join(', ')} },\n`;
  }
  lua += '    },\n    hud = {\n';
  for (const [k, v] of Object.entries(tokens.hud)) {
    assertLuaKey('hud', k);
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
  return lua;
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
  const tokens = JSON.parse(readFileSync(resolve(root, 'design/tokens.json'), 'utf8'));
  writeFileSync(resolve(root, 'client/theme.lua'), renderThemeLua(tokens));
  console.log('tokens: ok');
}
