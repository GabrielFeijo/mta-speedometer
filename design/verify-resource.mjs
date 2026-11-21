import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const failures = [];

function fail(check, message) {
  failures.push(`[${check}] ${message}`);
}

function readUtf8(relPath) {
  return readFileSync(resolve(root, relPath), 'utf8').replace(/\r\n/g, '\n');
}

function walkFiles(dirRel = '') {
  const absDir = resolve(root, dirRel);
  const results = [];
  for (const entry of readdirSync(absDir)) {
    if (entry === '.git' || entry === 'node_modules') {
      continue;
    }
    const rel = dirRel ? join(dirRel, entry) : entry;
    const st = statSync(resolve(root, rel));
    if (st.isDirectory()) {
      results.push({ rel, isDir: true, name: entry });
      results.push(...walkFiles(rel));
    } else {
      results.push({ rel, isDir: false, name: entry });
    }
  }
  return results;
}

function verifyTokenSync() {
  const t = JSON.parse(readUtf8('design/tokens.json'));
  const hexRe = /^#[0-9a-fA-F]{6}$/;
  const rgb = (hex) => {
    if (typeof hex !== 'string' || !hexRe.test(hex)) {
      throw new Error(`Invalid hex token: ${String(hex)}`);
    }
    const h = hex.slice(1);
    return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
  };
  let expected = 'MtaSpeedoTheme = {\n    color = {\n';
  for (const [k, v] of Object.entries(t.color)) {
    expected += `        ${k} = { ${rgb(v).join(', ')} },\n`;
  }
  expected += '    },\n    hud = {\n';
  for (const [k, v] of Object.entries(t.hud)) {
    expected += `        ${k} = ${v},\n`;
  }
  expected += '    },\n}\n\n';
  expected += `function MtaSpeedoTheme.rgba(name, alpha)
    local c = MtaSpeedoTheme.color[name] or MtaSpeedoTheme.color.ink
    return tocolor(c[1], c[2], c[3], alpha or 255)
end
`;
  const actual = readUtf8('client/theme.lua');
  if (actual !== expected) {
    fail('tokens', 'client/theme.lua is out of sync with design/tokens.json');
  }
}

function verifyManifest() {
  const meta = readUtf8('meta.xml');
  const scriptSrcs = [...meta.matchAll(/<script\s+[^>]*src="([^"]+)"[^>]*>/g)].map((m) => m[1]);
  const fileSrcs = [...meta.matchAll(/<file\s+[^>]*src="([^"]+)"[^>]*>/g)].map((m) => m[1]);
  const allRefs = [...scriptSrcs, ...fileSrcs];

  for (const ref of allRefs) {
    if (!existsSync(resolve(root, ref))) {
      fail('manifest', `Missing file referenced in meta.xml: ${ref}`);
    }
    if (
      ref === 'README.md' ||
      ref === 'DESIGN.md' ||
      ref === 'AGENTS.md' ||
      ref.startsWith('docs/') ||
      ref.startsWith('design/') ||
      /ofl-.*\.txt$/i.test(ref)
    ) {
      fail('manifest', `Forbidden non-runtime file in meta.xml: ${ref}`);
    }
  }

  const expectedOrder = [
    'config.lua',
    'server/window-sync.lua',
    'client/theme.lua',
    'client/ui-kit.lua',
    'client/fonts.lua',
    'client/icons.lua',
    'client/vehicle-profile.lua',
    'client/rpm-engine.lua',
    'client/telemetry.lua',
    'client/hud-formatters.lua',
    'client/hud-widgets.lua',
    'client/hud.lua',
    'client/commands.lua',
  ];
  if (JSON.stringify(scriptSrcs) !== JSON.stringify(expectedOrder)) {
    fail('manifest', `Unexpected script load order in meta.xml: ${scriptSrcs.join(' -> ')}`);
  }

  const requiredExports = [
    'getVehicleSpeed',
    'getVehicleRPM',
    'showSpeedo',
    'hideSpeedo',
    'setSpeedoVisible',
  ];
  for (const fn of requiredExports) {
    const re = new RegExp(`<export\\s+function="${fn}"\\s+type="client"\\s*/>`);
    if (!re.test(meta)) {
      fail('exports', `Missing required client export in meta.xml: ${fn}`);
    }
  }
}

function verifyKebabCase(entries) {
  const reserved = new Set(['meta.xml', 'README.md', 'DESIGN.md', 'AGENTS.md', '.gitignore']);
  const dirRe = /^[a-z0-9]+(-[a-z0-9]+)*$/;
  const fileRe = /^[a-z0-9]+(-[a-z0-9]+)*\.[a-z0-9]+$/;

  for (const entry of entries) {
    const normRel = entry.rel.replace(/\\/g, '/');
    if (entry.isDir) {
      if (!dirRe.test(entry.name)) {
        fail('kebab-case', `Directory name is not kebab-case: ${normRel}`);
      }
      continue;
    }
    if (reserved.has(entry.name)) {
      continue;
    }
    if (!fileRe.test(entry.name)) {
      fail('kebab-case', `File name is not kebab-case: ${normRel}`);
    }
  }
}

function scanLuaSource(source, stripComments) {
  let code = '';
  let i = 0;
  let hasComment = false;
  const n = source.length;

  const matchLongBracket = (idx) => {
    if (source[idx] !== '[') {
      return -1;
    }
    let eq = 0;
    let j = idx + 1;
    while (j < n && source[j] === '=') {
      eq++;
      j++;
    }
    return source[j] === '[' ? eq : -1;
  };

  while (i < n) {
    const ch = source[i];
    if (ch === '-' && source[i + 1] === '-') {
      hasComment = true;
      const eq = matchLongBracket(i + 2);
      if (eq >= 0) {
        const close = ']' + '='.repeat(eq) + ']';
        const end = source.indexOf(close, i + 4 + eq);
        i = end === -1 ? n : end + close.length;
      } else {
        const nl = source.indexOf('\n', i + 2);
        i = nl === -1 ? n : nl;
      }
      if (!stripComments) {
        code += '--';
      } else {
        code += ' ';
      }
      continue;
    }

    if (ch === '"' || ch === "'") {
      const quote = ch;
      i++;
      while (i < n) {
        if (source[i] === '\\') {
          i += 2;
          continue;
        }
        if (source[i] === quote) {
          i++;
          break;
        }
        i++;
      }
      code += ' "" ';
      continue;
    }

    const eq = matchLongBracket(i);
    if (eq >= 0) {
      const close = ']' + '='.repeat(eq) + ']';
      const end = source.indexOf(close, i + 2 + eq);
      i = end === -1 ? n : end + close.length;
      code += ' "" ';
      continue;
    }

    code += ch;
    i++;
  }

  return { code, hasComment };
}

function scanMjsForComments(source) {
  let i = 0;
  const n = source.length;
  let prevNonWs = '';

  const isRegexAllowed = (ch) =>
    ch === '' || '(=[,;:!&|?{}+-~*/%^<>'.includes(ch);

  while (i < n) {
    const ch = source[i];
    if (ch === '"' || ch === "'" || ch === '`') {
      const quote = ch;
      i++;
      while (i < n) {
        if (source[i] === '\\') {
          i += 2;
          continue;
        }
        if (source[i] === quote) {
          i++;
          break;
        }
        i++;
      }
      prevNonWs = quote;
      continue;
    }
    if (ch === '/' && source[i + 1] === '/') {
      return true;
    }
    if (ch === '/' && source[i + 1] === '*') {
      return true;
    }
    if (ch === '/' && isRegexAllowed(prevNonWs)) {
      i++;
      let inClass = false;
      while (i < n) {
        if (source[i] === '\\') {
          i += 2;
          continue;
        }
        if (source[i] === '[') {
          inClass = true;
        } else if (source[i] === ']') {
          inClass = false;
        } else if (source[i] === '/' && !inClass) {
          i++;
          break;
        }
        i++;
      }
      prevNonWs = '/';
      continue;
    }
    if (!/\s/.test(ch)) {
      prevNonWs = ch;
    }
    i++;
  }
  return false;
}

function verifyLuaFiles(entries) {
  const luaFiles = entries.filter((e) => !e.isDir && e.rel.endsWith('.lua'));
  for (const file of luaFiles) {
    const normRel = file.rel.replace(/\\/g, '/');
    const raw = readUtf8(normRel);
    const allowComments = normRel === 'config.lua';
    const { code, hasComment } = scanLuaSource(raw, true);

    if (!allowComments && hasComment) {
      fail('comments', `Inline Lua comment found in ${normRel}`);
    }

    const pairs = { '(': ')', '{': '}', '[': ']' };
    const closers = new Set([')', '}', ']']);
    const brStack = [];
    for (let i = 0; i < code.length; i++) {
      const ch = code[i];
      if (pairs[ch]) {
        brStack.push(pairs[ch]);
      } else if (closers.has(ch)) {
        const expected = brStack.pop();
        if (expected !== ch) {
          fail('lua-syntax', `Mismatched bracket "${ch}" in ${normRel}`);
          break;
        }
      }
    }
    if (brStack.length > 0) {
      fail('lua-syntax', `Unclosed brackets in ${normRel}: ${brStack.join('')}`);
    }

    const tokens = code.match(/[A-Za-z_][A-Za-z0-9_]*/g) || [];
    const blockStack = [];
    let expectLoopDo = false;
    for (const tok of tokens) {
      if (tok === 'function' || tok === 'if') {
        blockStack.push(tok);
        expectLoopDo = false;
      } else if (tok === 'for' || tok === 'while') {
        blockStack.push(tok);
        expectLoopDo = true;
      } else if (tok === 'do') {
        if (expectLoopDo) {
          expectLoopDo = false;
        } else {
          blockStack.push('do');
        }
      } else if (tok === 'repeat') {
        blockStack.push('repeat');
        expectLoopDo = false;
      } else if (tok === 'end') {
        const top = blockStack.pop();
        if (!top || top === 'repeat') {
          fail('lua-syntax', `Unexpected "end" in ${normRel}`);
          break;
        }
        expectLoopDo = false;
      } else if (tok === 'until') {
        const top = blockStack.pop();
        if (top !== 'repeat') {
          fail('lua-syntax', `Unexpected "until" without "repeat" in ${normRel}`);
          break;
        }
        expectLoopDo = false;
      }
    }
    if (blockStack.length > 0) {
      fail('lua-syntax', `Unclosed Lua blocks in ${normRel}: ${blockStack.join(', ')}`);
    }
  }
}

function verifyMjsFiles(entries) {
  const mjsFiles = entries.filter((e) => !e.isDir && e.rel.endsWith('.mjs'));
  for (const file of mjsFiles) {
    const normRel = file.rel.replace(/\\/g, '/');
    const raw = readUtf8(normRel);
    if (scanMjsForComments(raw)) {
      fail('comments', `Inline JS comment found in ${normRel}`);
    }
  }
}

function verifyXmlTagBalance(xml, label) {
  const tagRe = /<\/?([A-Za-z0-9:_-]+)(?:\s[^>]*)?>/g;
  const stack = [];
  let match;
  while ((match = tagRe.exec(xml)) !== null) {
    const full = match[0];
    const tag = match[1];
    const selfClosing = full.endsWith('/>');
    if (full.startsWith('</')) {
      const top = stack.pop();
      if (top !== tag) {
        fail('xml', `Mismatched closing tag </${tag}> in ${label}`);
        return;
      }
    } else if (!selfClosing) {
      stack.push(tag);
    }
  }
  if (stack.length > 0) {
    fail('xml', `Unclosed XML tags in ${label}: ${stack.join(', ')}`);
  }
}

function verifySvgAndXml(entries) {
  const meta = readUtf8('meta.xml');
  if (!meta.includes('<meta>') || !meta.includes('</meta>')) {
    fail('xml', 'meta.xml missing root <meta> element');
  }
  verifyXmlTagBalance(meta, 'meta.xml');

  const svgs = entries.filter((e) => !e.isDir && e.rel.endsWith('.svg'));
  if (svgs.length === 0) {
    fail('svg', 'No SVG icons found');
  }
  for (const svg of svgs) {
    const normRel = svg.rel.replace(/\\/g, '/');
    const raw = readUtf8(normRel);
    if (raw.includes('<!-' + '-')) {
      fail('comments', `XML comment found in ${normRel}`);
    }
    if (!raw.includes('viewBox="0 0 24 24"')) {
      fail('svg', `Missing viewBox="0 0 24 24" in ${normRel}`);
    }
    if (!raw.includes('#FFFFFF')) {
      fail('svg', `Missing #FFFFFF stroke/fill color in ${normRel}`);
    }
    verifyXmlTagBalance(raw, normRel);
  }
}

const entries = walkFiles();
verifyTokenSync();
verifyManifest();
verifyKebabCase(entries);
verifyLuaFiles(entries);
verifyMjsFiles(entries);
verifySvgAndXml(entries);

if (failures.length > 0) {
  console.error('verify: failed');
  for (const msg of failures) {
    console.error(` - ${msg}`);
  }
  process.exit(1);
}

const summaryCount = entries.filter((e) => !e.isDir).length;
console.log(`verify: ok (${summaryCount} files checked across 7 rules, cwd=${relative(process.cwd(), root) || '.'})`);
