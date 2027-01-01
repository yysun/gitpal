// Discover color contributions from local VS Code manifests without loading extension code.
import { lstatSync, opendirSync } from 'node:fs'
import { homedir } from 'node:os'
import { isAbsolute, join } from 'node:path'
import { readJson, readTheme } from './theme.mjs'

function local(path) {
  return path && isAbsolute(path) && !/^[\\/]{2}/.test(path)
}

function directories(root, limit) {
  const names = []
  let dir
  try {
    if (!local(root) || !lstatSync(root).isDirectory()) return names
    dir = opendirSync(root)
    for (let i = 0; i < limit; i++) {
      const entry = dir.readSync()
      if (!entry) break
      if (entry.isDirectory()) names.push(entry.name)
    }
  } catch { /* missing or inaccessible install */ }
  finally { dir?.closeSync() }
  return names
}

function roots({ platform = process.platform, home = homedir(), env = process.env, applications = '/Applications' }) {
  const paths = new Set()
  if (platform === 'win32') {
    const user = env.LOCALAPPDATA || join(home, 'AppData', 'Local')
    for (const base of [join(user, 'Programs'), env.ProgramFiles, env['ProgramFiles(x86)']]) {
      if (!local(base)) continue
      const install = join(base, 'Microsoft VS Code')
      paths.add(join(install, 'resources', 'app', 'extensions'))
      for (const version of directories(install, 128)) {
        if (/^[a-f0-9]{8,40}$/i.test(version)) paths.add(join(install, version, 'resources', 'app', 'extensions'))
      }
    }
  } else if (platform === 'darwin') {
    for (const base of [applications, join(home, 'Applications')]) {
      paths.add(join(base, 'Visual Studio Code.app', 'Contents', 'Resources', 'app', 'extensions'))
    }
  }
  paths.add(env.VSCODE_EXTENSIONS || join(home, '.vscode', 'extensions'))
  return paths
}

function themePath(folder, path) {
  if (typeof path !== 'string' || path.length > 1024) throw Error('Invalid path')
  const parts = path.replace(/^\.[\\/]/, '').split(/[\\/]/)
  if (parts.length > 16 || parts.some(part => !part || /[:\x00-\x1f]|[. ]$/.test(part))) throw Error('Unsafe path')
  const file = parts.pop()
  for (const part of parts) {
    folder = join(folder, part)
    if (!lstatSync(folder).isDirectory()) throw Error('Linked directory')
  }
  return join(folder, file)
}

function label(text) {
  return typeof text === 'string' ? text.replace(/[\x00-\x1f\x7f]/g, ' ').trim().toWellFormed().slice(0, 100).toWellFormed() : ''
}

export function discoverThemes(options = {}) {
  const budget = { remaining: 64 * 1024 * 1024 }
  const packages = new Map()
  const compare = new Intl.Collator('en', { numeric: true, sensitivity: 'base' }).compare
  let folders = 2048
  for (const root of roots(options)) {
    for (const dir of directories(root, folders)) {
      folders--
      const folder = join(root, dir)
      try {
        if (!lstatSync(folder).isDirectory()) continue
        const manifest = readJson(join(folder, 'package.json'), budget)
        const themes = manifest?.contributes?.themes
        if (!Array.isArray(themes) || !themes.length) continue
        const id = [label(manifest.publisher), label(manifest.name)].filter(Boolean).join('.') || dir
        const version = label(manifest.version)
        const key = id.toLowerCase()
        if (!packages.has(key) || compare(version, packages.get(key).version) > 0) {
          packages.set(key, { folder, version, id, themes })
        }
      } catch { /* One broken extension must not hide its neighbors. */ }
    }
  }

  const items = []
  let attempts = 2048
  let bytes = 4 * 1024 * 1024
  outer: for (const { folder, id, themes } of packages.values()) {
    let strings
    try { strings = readJson(join(folder, 'package.nls.json'), budget) } catch {}
    for (const entry of themes) {
      if (--attempts < 0 || items.length >= 512) break outer
      try {
        const { name, colors } = readTheme(themePath(folder, entry.path), budget)
        // Sparse light themes can rely on the host for their entire base surface.
        if (entry.uiTheme === 'vs' || entry.uiTheme === 'hc-light') colors['editor.background'] ??= '#ffffff'
        const raw = label(entry.label)
        const translated = /^%(.+)%$/.exec(raw)
        const title = (translated ? label(strings?.[translated[1]]) : raw) || label(entry.id) || name
        const item = { name: title, extension: id, colors }
        const size = Buffer.byteLength(JSON.stringify(item))
        if (size > bytes || size > 128 * 1024) continue
        bytes -= size
        items.push(item)
      } catch { /* Unsupported theme or missing file. */ }
    }
  }
  items.sort((a, b) => compare(a.name, b.name) || compare(a.extension, b.extension))
  return { items }
}
