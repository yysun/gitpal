import { createServer } from 'node:http'
import { randomUUID } from 'node:crypto'
import { createReadStream, lstatSync, realpathSync } from 'node:fs'
import { extname, join } from 'node:path'
import { pipeline } from 'node:stream'
import { fileURLToPath } from 'node:url'

const types = new Map(Object.entries({
  html: 'text/html', htm: 'text/html', css: 'text/css', js: 'text/javascript', mjs: 'text/javascript',
  svg: 'image/svg+xml', png: 'image/png', gif: 'image/gif', jpg: 'image/jpeg', jpeg: 'image/jpeg',
  webp: 'image/webp', ico: 'image/x-icon', avif: 'image/avif', woff: 'font/woff', woff2: 'font/woff2',
  ttf: 'font/ttf', wasm: 'application/wasm', mp4: 'video/mp4', mp3: 'audio/mpeg', json: 'application/json'
}))

// Only the local image reader may traverse hidden folders. Never follow links,
// enter Git metadata, or interpret Windows device names or data streams.
export function resolveFile(root, parts, localImage = false) {
  let file = root
  for (const part of parts) {
    if (!part || (!localImage && part.startsWith('.')) || /^\.git$/i.test(part) || /[\\/:\x00]|[. ]$/.test(part) ||
        /^(con|prn|aux|nul|com\d|lpt\d)(\.|$)/i.test(part)) throw Error('Invalid path')
    file = join(file, part)
    if (lstatSync(file).isSymbolicLink()) throw Error('Link')
  }
  if (!lstatSync(file).isFile() || realpathSync.native(file) !== file) throw Error('Invalid file')
  return file
}

export async function serve(root, path, idleMs = 15 * 60_000) {
  const parts = path.split('/')
  if (!/\.html?$/i.test(path) || realpathSync.native(root) !== root) throw Error('Invalid page')
  resolveFile(root, parts)
  const directory = parts.slice(0, -1)
  const prefix = '/' + randomUUID() + '/'
  let host
  const stop = () => { server.close(); server.closeAllConnections() }
  const timer = setTimeout(stop, idleMs).unref()
  const server = createServer((req, res) => {
    res.setHeader('Cache-Control', 'no-store')
    res.setHeader('Referrer-Policy', 'same-origin')
    res.setHeader('X-Content-Type-Options', 'nosniff')
    res.setHeader('Content-Security-Policy', "frame-ancestors 'none'; worker-src 'none'")
    try {
      if (req.headers.host !== host || !['GET', 'HEAD'].includes(req.method)) throw Error()
      // Relative URLs retain the random prefix. Root-relative assets lose it,
      // so accept them only from this origin, never a direct or cross-site visit.
      const scoped = req.url.startsWith(prefix)
      if (!scoped && (req.headers['sec-fetch-site'] !== 'same-origin' ||
          !req.headers.referer?.startsWith('http://' + host + '/'))) throw Error()
      const name = req.url.slice(scoped ? prefix.length : 1).split('?')[0]
      const target = name.split('/').map(decodeURIComponent)
      const type = types.get(extname(target.at(-1)).slice(1).toLowerCase())
      if (!type) throw Error()
      const inside = directory.every((part, i) => part === target[i])
      const shared = /^(assets|static|css|js|images|fonts|data)$/i.test(target[0]) || type === 'text/css'
      if (!inside && (!shared || type === 'text/html')) throw Error()
      const file = resolveFile(root, target)
      timer.refresh()
      res.setHeader('Content-Type', type)
      if (req.method === 'HEAD') return res.end()
      pipeline(createReadStream(file), res, () => {})
    } catch {
      res.writeHead(404).end()
    }
  })
  server.once('close', () => clearTimeout(timer))
  await new Promise((resolve, reject) => server.once('error', reject).listen(0, '127.0.0.1', resolve))
  host = '127.0.0.1:' + server.address().port
  return { server, stop, url: 'http://' + host + prefix + parts.map(encodeURIComponent).join('/') }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { root, path } = JSON.parse(Buffer.from(process.argv[2], 'base64').toString())
  const { url, server, stop } = await serve(root, path)
  process.stdin.resume().once('end', stop)
  server.once('close', () => process.stdin.destroy())
  console.log(url)
}
