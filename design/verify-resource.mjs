import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { renderThemeLua } from './build-tokens.mjs';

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
  try {
    const tokens = JSON.parse(readUtf8('design/tokens.json'));
    const expected = renderThemeLua(tokens).replace(/\r\n/g, '\n');
    const actual = readUtf8('client/theme.lua');
    if (actual !== expected) {
      fail('tokens', 'client/theme.lua is out of sync with design/tokens.json');
    }
  } catch (err) {
    fail('tokens', err && err.message ? err.message : String(err));
  }
}

function parseXmlAttrs(tagBody) {
  const attrs = {};
  for (const m of tagBody.matchAll(/([A-Za-z0-9:_-]+)\s*=\s*"([^"]*)"/g)) {
    attrs[m[1]] = m[2];
  }
  return attrs;
}

function verifyManifest(entries) {
  const meta = readUtf8('meta.xml');
  const scriptEntries = [...meta.matchAll(/<script\s+([^>]*?)\s*\/?>/g)].map((m) => parseXmlAttrs(m[1]));
  const fileEntries = [...meta.matchAll(/<file\s+([^>]*?)\s*\/?>/g)].map((m) => parseXmlAttrs(m[1]));
  const exportEntries = [...meta.matchAll(/<export\s+([^>]*?)\s*\/?>/g)].map((m) => parseXmlAttrs(m[1]));

  const scriptSrcs = scriptEntries.map((a) => a.src).filter(Boolean);
  const fileSrcs = fileEntries.map((a) => a.src).filter(Boolean);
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

  const declaredScripts = new Set(scriptSrcs);
  const declaredFiles = new Set(fileSrcs);
  for (const entry of entries) {
    if (entry.isDir) {
      continue;
    }
    const normRel = entry.rel.replace(/\\/g, '/');
    if (normRel.endsWith('.lua')) {
      if (!declaredScripts.has(normRel)) {
        fail('manifest', `Orphan Lua script not declared in meta.xml: ${normRel}`);
      }
    } else if (/^assets\/(fonts\/.*\.ttf|icons\/.*\.svg|sounds\/.*)$/i.test(normRel)) {
      if (!declaredFiles.has(normRel)) {
        fail('manifest', `Orphan runtime asset not declared in meta.xml: ${normRel}`);
      }
    }
  }

  const clientSource = scriptEntries
    .filter((a) => a.src && (a.type === 'client' || a.type === 'shared') && existsSync(resolve(root, a.src)))
    .map((a) => readUtf8(a.src))
    .join('\n');

  const requiredExports = [
    'getVehicleSpeed',
    'getVehicleRPM',
    'showSpeedo',
    'hideSpeedo',
    'setSpeedoVisible',
  ];
  for (const fn of requiredExports) {
    const found = exportEntries.some((a) => a.function === fn && a.type === 'client');
    if (!found) {
      fail('exports', `Missing required client export in meta.xml: ${fn}`);
    }
  }
  for (const exp of exportEntries) {
    if (exp.type === 'client' && exp.function) {
      const defRe = new RegExp(`^\\s*function\\s+${exp.function}\\s*\\(`, 'm');
      if (!defRe.test(clientSource)) {
        fail('exports', `Declared client export has no implementation: ${exp.function}`);
      }
    }
  }

  if (existsSync(resolve(root, 'client/icons.lua'))) {
    const iconsLua = readUtf8('client/icons.lua');
    const registeredPaths = new Set([...iconsLua.matchAll(/"(assets\/icons\/[^"]+\.svg)"/g)].map((m) => m[1]));
    for (const reg of registeredPaths) {
      if (!existsSync(resolve(root, reg))) {
        fail('icons', `Icon registered in client/icons.lua does not exist: ${reg}`);
      }
    }
    for (const entry of entries) {
      const normRel = entry.rel.replace(/\\/g, '/');
      if (!entry.isDir && /^assets\/icons\/.*\.svg$/.test(normRel) && !registeredPaths.has(normRel)) {
        fail('icons', `SVG icon missing from client/icons.lua registry: ${normRel}`);
      }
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

const LUA_KEYWORDS = new Set([
  'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function',
  'if', 'in', 'local', 'nil', 'not', 'or', 'repeat', 'return', 'then',
  'true', 'until', 'while',
]);

function tokenizeLua(source, normRel) {
  const tokens = [];
  let i = 0;
  let line = 1;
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

  const countNewlines = (str) => {
    let c = 0;
    for (let k = 0; k < str.length; k++) {
      if (str[k] === '\n') {
        c++;
      }
    }
    return c;
  };

  while (i < n) {
    const ch = source[i];
    if (ch === '\n') {
      line++;
      i++;
      continue;
    }
    if (/\s/.test(ch)) {
      i++;
      continue;
    }

    if (ch === '-' && source[i + 1] === '-') {
      hasComment = true;
      const eq = matchLongBracket(i + 2);
      if (eq >= 0) {
        const close = ']' + '='.repeat(eq) + ']';
        const start = i + 4 + eq;
        const end = source.indexOf(close, start);
        if (end === -1) {
          fail('lua-syntax', `Unclosed long comment in ${normRel}:${line}`);
          break;
        }
        line += countNewlines(source.slice(start, end));
        i = end + close.length;
      } else {
        const nl = source.indexOf('\n', i + 2);
        i = nl === -1 ? n : nl;
      }
      continue;
    }

    if (ch === '"' || ch === "'") {
      const quote = ch;
      const startLine = line;
      i++;
      let closed = false;
      while (i < n) {
        if (source[i] === '\n') {
          fail('lua-syntax', `Unescaped newline in string literal in ${normRel}:${startLine}`);
          break;
        }
        if (source[i] === '\\') {
          if (source[i + 1] === '\n') {
            line++;
          }
          i += 2;
          continue;
        }
        if (source[i] === quote) {
          i++;
          closed = true;
          break;
        }
        i++;
      }
      if (!closed) {
        fail('lua-syntax', `Unclosed string literal in ${normRel}:${startLine}`);
      }
      tokens.push({ type: 'string', value: quote, line: startLine });
      continue;
    }

    const eq = matchLongBracket(i);
    if (eq >= 0) {
      const close = ']' + '='.repeat(eq) + ']';
      const start = i + 2 + eq;
      const startLine = line;
      const end = source.indexOf(close, start);
      if (end === -1) {
        fail('lua-syntax', `Unclosed long string in ${normRel}:${startLine}`);
        break;
      }
      line += countNewlines(source.slice(start, end));
      i = end + close.length;
      tokens.push({ type: 'string', value: '[[', line: startLine });
      continue;
    }

    if (/[0-9]/.test(ch) || (ch === '.' && /[0-9]/.test(source[i + 1] || ''))) {
      const numMatch = source.slice(i).match(/^(0[xX][0-9a-fA-F]+|\d*\.?\d+(?:[eE][+-]?\d+)?)/);
      const val = numMatch ? numMatch[0] : ch;
      tokens.push({ type: 'number', value: val, line });
      i += val.length;
      continue;
    }

    if (/[A-Za-z_]/.test(ch)) {
      const idMatch = source.slice(i).match(/^[A-Za-z_][A-Za-z0-9_]*/);
      const val = idMatch[0];
      tokens.push({ type: LUA_KEYWORDS.has(val) ? 'keyword' : 'ident', value: val, line });
      i += val.length;
      continue;
    }

    const three = source.slice(i, i + 3);
    if (three === '...') {
      tokens.push({ type: 'punct', value: '...', line });
      i += 3;
      continue;
    }
    const two = source.slice(i, i + 2);
    if (two === '==' || two === '~=' || two === '<=' || two === '>=' || two === '..') {
      tokens.push({ type: 'punct', value: two, line });
      i += 2;
      continue;
    }

    tokens.push({ type: 'punct', value: ch, line });
    i++;
  }

  return { tokens, hasComment };
}

function validateLuaTokenStream(tokens, normRel) {
  const pairs = { '(': ')', '{': '}', '[': ']' };
  const closers = new Set([')', '}', ']']);
  const brStack = [];
  const blockStack = [];
  const invalidPairs = new Set(['(,', ',)', '{,', ',,', ',;']);

  for (let idx = 0; idx < tokens.length; idx++) {
    const tok = tokens[idx];
    const prev = idx > 0 ? tokens[idx - 1] : null;
    const isFieldKey = prev && prev.type === 'punct' && (prev.value === '.' || prev.value === ':');

    if (prev && prev.type === 'punct' && tok.type === 'punct') {
      if (prev.value === '=' && tok.value === '=') {
        fail('lua-syntax', `Unexpected "=" after "=" in ${normRel}:${tok.line}`);
        return;
      }
      if (invalidPairs.has(prev.value + tok.value)) {
        fail('lua-syntax', `Unexpected "${prev.value}${tok.value}" in ${normRel}:${tok.line}`);
        return;
      }
    }

    if (tok.type === 'punct') {
      if (pairs[tok.value]) {
        brStack.push({ close: pairs[tok.value], line: tok.line });
      } else if (closers.has(tok.value)) {
        const expected = brStack.pop();
        if (!expected || expected.close !== tok.value) {
          fail('lua-syntax', `Mismatched bracket "${tok.value}" in ${normRel}:${tok.line}`);
          return;
        }
      }
      continue;
    }

    if (tok.type !== 'keyword' || isFieldKey) {
      continue;
    }

    const kw = tok.value;
    if (kw === 'function') {
      blockStack.push({ kind: 'function', line: tok.line });
    } else if (kw === 'if') {
      blockStack.push({ kind: 'if', expectThen: true, seenElse: false, line: tok.line });
    } else if (kw === 'then') {
      const top = blockStack[blockStack.length - 1];
      if (!top || top.kind !== 'if' || !top.expectThen) {
        fail('lua-syntax', `Unexpected "then" in ${normRel}:${tok.line}`);
        return;
      }
      top.expectThen = false;
    } else if (kw === 'elseif') {
      const top = blockStack[blockStack.length - 1];
      if (!top || top.kind !== 'if' || top.expectThen || top.seenElse) {
        fail('lua-syntax', `Unexpected "elseif" in ${normRel}:${tok.line}`);
        return;
      }
      top.expectThen = true;
    } else if (kw === 'else') {
      const top = blockStack[blockStack.length - 1];
      if (!top || top.kind !== 'if' || top.expectThen || top.seenElse) {
        fail('lua-syntax', `Unexpected "else" in ${normRel}:${tok.line}`);
        return;
      }
      top.seenElse = true;
    } else if (kw === 'for' || kw === 'while') {
      blockStack.push({ kind: kw, expectDo: true, line: tok.line });
    } else if (kw === 'do') {
      const top = blockStack[blockStack.length - 1];
      if (top && top.expectDo) {
        top.expectDo = false;
      } else {
        blockStack.push({ kind: 'do', line: tok.line });
      }
    } else if (kw === 'repeat') {
      blockStack.push({ kind: 'repeat', line: tok.line });
    } else if (kw === 'until') {
      const top = blockStack.pop();
      if (!top || top.kind !== 'repeat') {
        fail('lua-syntax', `Unexpected "until" without "repeat" in ${normRel}:${tok.line}`);
        return;
      }
    } else if (kw === 'end') {
      const top = blockStack.pop();
      if (!top || top.kind === 'repeat' || top.expectThen || top.expectDo) {
        fail('lua-syntax', `Unexpected "end" in ${normRel}:${tok.line}`);
        return;
      }
    }
  }

  if (brStack.length > 0) {
    fail('lua-syntax', `Unclosed brackets in ${normRel}: ${brStack.map((b) => b.close).join('')}`);
  }
  if (blockStack.length > 0) {
    fail('lua-syntax', `Unclosed Lua blocks in ${normRel}: ${blockStack.map((b) => b.kind).join(', ')}`);
  }
}

function verifyLuaFiles(entries) {
  const luaFiles = entries.filter((e) => !e.isDir && e.rel.endsWith('.lua'));
  for (const file of luaFiles) {
    const normRel = file.rel.replace(/\\/g, '/');
    const raw = readUtf8(normRel);
    const allowComments = normRel === 'config.lua';
    const { tokens, hasComment } = tokenizeLua(raw, normRel);

    if (!allowComments && hasComment) {
      fail('comments', `Inline Lua comment found in ${normRel}`);
    }
    validateLuaTokenStream(tokens, normRel);
  }
}

const JS_REGEX_KEYWORDS = new Set([
  'return', 'case', 'throw', 'typeof', 'in', 'of', 'void',
  'delete', 'new', 'yield', 'await', 'else',
]);

function scanMjsForComments(source) {
  let i = 0;
  const n = source.length;
  let lastKind = 'start';
  let lastWord = '';
  const templateStack = [];

  const isRegexAllowed = () =>
    lastKind === 'start' ||
    lastKind === 'punct' ||
    (lastKind === 'word' && JS_REGEX_KEYWORDS.has(lastWord));

  const scanTemplateChunk = () => {
    while (i < n) {
      const ch = source[i];
      if (ch === '\\') {
        i += 2;
        continue;
      }
      if (ch === '`') {
        i++;
        lastKind = 'string';
        lastWord = '';
        return;
      }
      if (ch === '$' && source[i + 1] === '{') {
        i += 2;
        templateStack.push(0);
        lastKind = 'punct';
        lastWord = '';
        return;
      }
      i++;
    }
  };

  while (i < n) {
    const ch = source[i];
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
      lastKind = 'string';
      lastWord = '';
      continue;
    }

    if (ch === '`') {
      i++;
      scanTemplateChunk();
      continue;
    }

    if (ch === '{' && templateStack.length > 0) {
      templateStack[templateStack.length - 1]++;
      i++;
      lastKind = 'punct';
      lastWord = '';
      continue;
    }

    if (ch === '}' && templateStack.length > 0) {
      if (templateStack[templateStack.length - 1] === 0) {
        templateStack.pop();
        i++;
        scanTemplateChunk();
        continue;
      }
      templateStack[templateStack.length - 1]--;
      i++;
      lastKind = 'punct';
      lastWord = '';
      continue;
    }

    if (ch === '/' && source[i + 1] === '/') {
      return true;
    }
    if (ch === '/' && source[i + 1] === '*') {
      return true;
    }
    if (ch === '/' && isRegexAllowed()) {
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
      lastKind = 'regex';
      lastWord = '';
      continue;
    }

    if (/[A-Za-z_$]/.test(ch)) {
      const m = source.slice(i).match(/^[A-Za-z_$][A-Za-z0-9_$]*/);
      lastKind = 'word';
      lastWord = m[0];
      i += lastWord.length;
      continue;
    }

    if (!/\s/.test(ch)) {
      lastKind = 'punct';
      lastWord = ch;
    }
    i++;
  }
  return false;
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
  const stack = [];
  let i = 0;
  const n = xml.length;
  while (i < n) {
    const lt = xml.indexOf('<', i);
    if (lt === -1) {
      break;
    }
    if (xml.startsWith('<?', lt)) {
      const endPi = xml.indexOf('?>', lt + 2);
      i = endPi === -1 ? n : endPi + 2;
      continue;
    }
    let j = lt + 1;
    let quote = null;
    while (j < n) {
      const c = xml[j];
      if (quote) {
        if (c === quote) {
          quote = null;
        }
      } else if (c === '"' || c === "'") {
        quote = c;
      } else if (c === '>') {
        break;
      }
      j++;
    }
    if (j >= n) {
      fail('xml', `Unclosed XML tag in ${label}`);
      return;
    }
    const inner = xml.slice(lt + 1, j).trim();
    i = j + 1;
    if (inner.startsWith('/')) {
      const tag = inner.slice(1).trim().split(/\s+/)[0];
      const top = stack.pop();
      if (top !== tag) {
        fail('xml', `Mismatched closing tag </${tag}> in ${label}`);
        return;
      }
    } else if (!inner.endsWith('/')) {
      const tag = inner.split(/\s+/)[0];
      stack.push(tag);
    }
  }
  if (stack.length > 0) {
    fail('xml', `Unclosed XML tags in ${label}: ${stack.join(', ')}`);
  }
}

function verifySvgAndXml(entries) {
  const meta = readUtf8('meta.xml');
  if (meta.includes('<!-' + '-')) {
    fail('comments', 'XML comment found in meta.xml');
  }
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
    const hexColors = raw.match(/#[0-9a-fA-F]{3,8}\b/g) || [];
    for (const hex of hexColors) {
      if (hex !== '#FFFFFF') {
        fail('svg', `Non-monochrome hex color ${hex} in ${normRel}`);
      }
    }
    verifyXmlTagBalance(raw, normRel);
  }
}

const entries = walkFiles();
verifyTokenSync();
verifyManifest(entries);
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
console.log(`verify: ok (${summaryCount} files checked across 8 rules, cwd=${relative(process.cwd(), root) || '.'})`);
