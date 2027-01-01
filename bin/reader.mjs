// One short-lived request per process. Watch notifications stay in the native helper.
import { readFileSync } from 'node:fs'
import { inspect, detail, discover, repository, write } from './repo.mjs'
import { preview } from './preview.mjs'

const explain = error => error.code === 'ENOENT' ? 'Missing file or folder' : error.message.slice(0, 320)
const attempt = read => { try { return read().text } catch (error) { return explain(error) } }

// The window may follow an open file (path), or one half of its changes (side).
function refresh({ root, git, path, kind, side }, opening = false) {
  const result = inspect(root, git, opening)
  if (result.root !== root) return result
  if (path) {
    result.preview = attempt(() => detail({ root, action: kind, path, side }, git))
    if (kind === 'file') result.markup = preview(path, result.preview, side === 'staged' ? null : root)
  }
  return result
}

try {
  // Writes arrive in a file, because a long list of paths does not fit on a command line.
  const [source, file] = process.argv.slice(2)
  const request = JSON.parse(source === '--file' ? readFileSync(file, 'utf8') : Buffer.from(source, 'base64').toString())

  if (request.action === 'add-desktop') {
    const { addToDesktop } = await import('./desktop.mjs')
    respond({ message: addToDesktop() })
  } else if (request.action === 'add-claude') {
    const { addToClaude } = await import('./claude.mjs')
    respond({ message: addToClaude() })
  } else if (request.action === 'add-codex') {
    const { addToCodex } = await import('./codex.mjs')
    const { root } = repository(request.root, request.git)
    if (root !== request.root) throw Error('Repository changed. Reopen it before adding GitPal.')
    respond({ message: addToCodex(root) })
  } else if (request.action === 'scan') respond(discover(request.root))
  else if (['stage', 'unstage', 'commit', 'switch', 'fetch', 'pull', 'push', 'remove'].includes(request.action)) {
    let result
    try { result = write(request, request.git) }
    catch (error) { result = { error: error.message } }
    // The write stands even if this read fails. The window then refreshes by itself.
    try { result.fresh = refresh(request) } catch {}
    respond(result)
  } else if (request.action === 'inspect' || request.action === 'refresh') respond(refresh(request, request.action === 'inspect'))
  else if (request.action === 'theme') respond((await import('./theme.mjs')).readTheme(request.path))
  else if (request.action === 'themes') respond((await import('./themes.mjs')).discoverThemes())
  else {
    const result = detail(request, request.git)
    if (request.action === 'file') result.markup = preview(request.path, result.text,
      request.oid || request.side === 'staged' ? null : request.root)
    respond(result)
  }
} catch (error) {
  respond({ error: explain(error) })
}

function respond(value) {
  process.stdout.write(Buffer.from(JSON.stringify(value)).toString('base64'))
}
