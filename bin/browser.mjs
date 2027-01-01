import { createServer } from 'node:http'
import { randomUUID } from 'node:crypto'
import { createReadStream, lstatSync, readFileSync, realpathSync } from 'node:fs'
import { createRequire } from 'node:module'
import { extname, join } from 'node:path'
import { pipeline } from 'node:stream'
import { fileURLToPath } from 'node:url'

const types = new Map(Object.entries({
  html: 'text/html', htm: 'text/html', css: 'text/css', js: 'text/javascript', mjs: 'text/javascript',
  svg: 'image/svg+xml', png: 'image/png', gif: 'image/gif', jpg: 'image/jpeg', jpeg: 'image/jpeg',
  webp: 'image/webp', ico: 'image/x-icon', avif: 'image/avif', woff: 'font/woff', woff2: 'font/woff2',
  ttf: 'font/ttf', wasm: 'application/wasm', mp4: 'video/mp4', mp3: 'audio/mpeg', json: 'application/json'
}))

const isMarkdown = name => /\.(md|markdown)$/i.test(name)

// Keep raw HTML escaped and constrain the generated document to local images.
// Read again on reload so a browser refresh picks up edits.
function markdownPage(text, title, onImage) {
  const MarkdownIt = createRequire(import.meta.url)('markdown-it')
  const md = new MarkdownIt()
  if (text.includes('\0')) return 'Binary file'
  if (onImage) {
    const renderImage = md.renderer.rules.image
    md.renderer.rules.image = (tokens, index, ...args) => {
      onImage(tokens[index].attrGet('src'))
      return renderImage(tokens, index, ...args)
    }
  }
  return `<!doctype html>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${md.utils.escapeHtml(title)} · GitPal</title>
<style>
  :root { color-scheme: light dark; --line: #8995a755; --accent: #0969da }
  @media (prefers-color-scheme: dark) { :root { --accent: #7fcfff } }
  body { margin: auto; max-width: 54rem; padding: 2rem clamp(1rem,5vw,4rem); font: 1rem/1.65 system-ui,sans-serif; overflow-wrap: anywhere }
  h1,h2 { border-bottom: 1px solid var(--line); padding-bottom: .3em }
  h1,h2,h3 { line-height: 1.25; margin-top: 1.5em }
  h1:first-child { margin-top: 0 }
  a { color: var(--accent) }
  img { max-width: 100%; height: auto }
  pre,code { background: #8995a71c; border-radius: .35rem }
  code { padding: .15em .3em }
  pre { padding: 1rem; overflow: auto }
  pre code { background: none; padding: 0 }
  table { display: block; overflow: auto; border-collapse: collapse }
  th,td { padding: .4rem .8rem; border: 1px solid var(--line) }
  blockquote { margin-left: 0; padding-left: 1rem; border-left: .25rem solid var(--line) }
</style>
<main>${md.render(text)}</main>`
}

// Local previews may traverse hidden folders. Never follow links,
// enter Git metadata, or interpret Windows device names or data streams.
export function resolveFile(root, parts, allowHidden = false) {
  let file = root
  for (const part of parts) {
    if (!part || (!allowHidden && part.startsWith('.')) || /^\.git$/i.test(part) || /[\\/:\x00]|[. ]$/.test(part) ||
        /^(con|prn|aux|nul|com\d|lpt\d)(\.|$)/i.test(part)) throw Error('Invalid path')
    file = join(file, part)
    if (lstatSync(file).isSymbolicLink()) throw Error('Link')
  }
  if (!lstatSync(file).isFile() || realpathSync.native(file) !== file) throw Error('Invalid file')
  return file
}

export async function serve(root, path, idleMs = 15 * 60_000, snapshot) {
  const parts = path.split('/')
  const markdown = isMarkdown(path)
  if ((!markdown && !/\.html?$/i.test(path)) || realpathSync.native(root) !== root) throw Error('Invalid page')
  if (snapshot === undefined) resolveFile(root, parts, markdown)
  const directory = parts.slice(0, -1)
  const prefix = '/' + randomUUID() + '/'
  const pagePath = parts.map(encodeURIComponent).join('/')
  const images = new Map()
  let page = snapshot?.text
  if (snapshot && markdown) {
    const base = new URL(pagePath, 'http://preview.invalid/')
    page = markdownPage(snapshot.text, parts.at(-1), src => {
      try {
        const url = new URL(src, base)
        if (url.origin !== base.origin) return
        const name = decodeURIComponent(url.pathname.slice(1))
        const type = types.get(extname(name).slice(1).toLowerCase())
        if (!type?.startsWith('image/') || images.has(name)) return
        const data = snapshot.image(name)
        if (data) images.set(name, data)
      } catch { /* Invalid image URLs retain their alt text. */ }
    })
  }
  let host
  const stop = () => { server.close(); server.closeAllConnections() }
  const timer = setTimeout(stop, idleMs).unref()
  const server = createServer((req, res) => {
    res.setHeader('Cache-Control', 'no-store')
    res.setHeader('Referrer-Policy', 'same-origin')
    res.setHeader('X-Content-Type-Options', 'nosniff')
    res.setHeader('Content-Security-Policy', markdown
      ? "default-src 'none'; style-src 'unsafe-inline'; img-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
      : "frame-ancestors 'none'; worker-src 'none'")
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
      // Historical and staged pages must never pull assets from the working tree.
      if (snapshot) {
        const resource = target.join('/')
        const main = scoped && resource === path
        const body = main ? page : images.get(resource)
        if (body === undefined) throw Error()
        timer.refresh()
        res.setHeader('Content-Type', main ? 'text/html; charset=utf-8' : type)
        return res.end(body)
      }
      if (markdown) {
        if (isMarkdown(target.at(-1))) {
          const file = resolveFile(root, target, true)
          const page = lstatSync(file).size > 512 * 1024 ? 'File exceeds 512 KiB preview limit' :
            markdownPage(readFileSync(file, 'utf8'), target.at(-1))
          timer.refresh()
          res.setHeader('Content-Type', 'text/html; charset=utf-8')
          return res.end(page)
        }
        if (!type?.startsWith('image/')) throw Error()
      } else {
        const inside = directory.every((part, i) => part === target[i])
        const shared = /^(assets|static|css|js|images|fonts|data)$/i.test(target[0]) || type === 'text/css'
        if (!type || !inside && (!shared || type === 'text/html')) throw Error()
      }
      const file = resolveFile(root, target, markdown)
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
  return { server, stop, url: 'http://' + host + prefix + pagePath }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const request = JSON.parse(Buffer.from(process.argv[2], 'base64').toString())
  const { root, path, oid, side } = request
  let snapshot
  if (oid || side === 'staged') {
    const { pageSnapshot } = await import('./repo.mjs')
    snapshot = pageSnapshot(request)
  }
  const { url, server, stop } = await serve(root, path, undefined, snapshot)
  process.stdin.resume().once('end', stop)
  server.once('close', () => process.stdin.destroy())
  console.log(url)
}
