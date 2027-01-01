// Resolve local VS Code theme data. GitPal's theme engine decides which colors it uses.
import { closeSync, constants, fstatSync, lstatSync, openSync, readSync } from 'node:fs'
import { basename, dirname, extname, isAbsolute, join } from 'node:path'

// Leave strings intact and replace comments with whitespace so tokens can't run together.
function parseTheme(bytes) {
  const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes)
  const parts = []
  let start = 0
  let previous = ''
  let comma = -1
  for (let i = 0; i < text.length; i++) {
    const c = text[i]
    if (c === '"') {
      while (++i < text.length && text[i] !== '"') if (text[i] === '\\') i++
    } else if (c === '/' && (text[i+1] === '/' || text[i+1] === '*')) {
      parts.push(text.slice(start, i), ' ')
      if (text[i+1] === '/') {
        while (i < text.length && !'\r\n'.includes(text[i])) i++
      } else {
        i = text.indexOf('*/', i+2)
        if (i < 0) throw Error('Unclosed theme comment')
        i++
      }
      start = i+1
      continue
    } else if (' \t\r\n'.includes(c)) continue
    if (c === ',' && !'{[,'.includes(previous)) {
      parts.push(text.slice(start, i))
      comma = parts.length
      parts.push(',')
      start = i+1
    } else {
      if (comma >= 0 && (c === '}' || c === ']')) parts[comma] = ''
      comma = -1
    }
    previous = c
  }
  parts.push(text.slice(start))
  return JSON.parse(parts.join(''))
}

function object(value) {
  return value && typeof value === 'object' && !Array.isArray(value)
}

// Both manifests and palettes have a per-file limit and can share a scan budget.
export function readJson(file, budget, limit = 2 * 1024 * 1024) {
  if (!lstatSync(file).isFile()) throw Error('Choose regular theme files without links.')
  const fd = openSync(file, constants.O_RDONLY | constants.O_NOFOLLOW | constants.O_NONBLOCK)
  try {
    const stat = fstatSync(fd)
    if (!stat.isFile() || stat.size > limit || stat.size > budget.remaining) {
      throw Error('Choose theme files totaling at most 2 MiB.')
    }
    budget.remaining -= stat.size
    const bytes = Buffer.alloc(stat.size)
    let offset = 0
    while (offset < bytes.length) {
      const count = readSync(fd, bytes, offset, bytes.length-offset)
      if (!count) throw Error('Theme changed while reading. Try again.')
      offset += count
    }
    try { return parseTheme(bytes) }
    catch { throw Error('Invalid UTF-8 JSON or JSONC in ' + basename(file)) }
  } finally { closeSync(fd) }
}

export function readTheme(path, budget = { remaining: 2 * 1024 * 1024 }) {
  if (typeof path !== 'string' || !isAbsolute(path) || /^[\\/]{2}/.test(path) ||
      (process.platform === 'win32' && !/^[a-z]:[\\/][^:]*$/i.test(path))) {
    throw Error('Choose a local theme file.')
  }
  const seen = new Set()
  const initial = budget.remaining
  function load(file) {
    if (!/\.jsonc?$/i.test(file)) throw Error('Choose a .json or .jsonc theme.')
    if (seen.has(file)) throw Error('Circular theme include.')
    if (seen.size >= 8) throw Error('A theme can include at most 8 files in total.')
    seen.add(file)
    const theme = readJson(file, budget, 2 * 1024 * 1024 - (initial - budget.remaining))
    if (!object(theme) || ('colors' in theme && !object(theme.colors))) {
      throw Error('Choose a VS Code theme with a colors object.')
    }
    let colors = {}
    if ('include' in theme) {
      const base = theme.include
      if (typeof base !== 'string' || !/^(?:\.\/)?[^/\\:\x00-\x1f]+\.jsonc?$/i.test(base)) {
        throw Error('Theme includes must be JSON or JSONC files in the same folder.')
      }
      colors = load(join(dirname(file), base)).colors
    }
    return { name: theme.name, colors: { ...colors, ...theme.colors } }
  }

  const theme = load(path)
  const title = typeof theme.name === 'string' ? theme.name.trim() : ''
  const fallback = basename(path, extname(path))
  const name = (title || fallback).replace(/[\x00-\x1f\x7f]/g, ' ').trim() || 'Imported theme'
  // Send only flat hex values through the process boundary, never syntax rules or nested data.
  const entries = Object.entries(theme.colors).filter(([key, value]) =>
    /^[\w.]+$/.test(key) && typeof value === 'string' && /^#(?:[\da-f]{3,4}|[\da-f]{6}|[\da-f]{8})$/i.test(value))
  if (!entries.length) throw Error('Choose a VS Code theme with hex values in colors.')
  return { name: Array.from(name.toWellFormed()).slice(0, 100).join(''), colors: Object.fromEntries(entries) }
}
