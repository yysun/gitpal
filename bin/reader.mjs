// One short-lived request per process. Watch notifications stay in the native helper.
import { readFileSync, realpathSync } from 'node:fs'
import { basename, dirname, isAbsolute } from 'node:path'
import { inspect, others, detail, discover, repository, write } from './repo.mjs'
import { preview } from './preview.mjs'

const explain = error => error.code === 'ENOENT' ? 'Missing file or folder' : error.message.slice(0, 320)
const attempt = read => { try { return read().text } catch (error) { return explain(error) } }

// The window may follow an open file (path), or one half of its changes (side). The file can
// belong to another worktree (at).
async function refresh({ action, root, git, path, kind, side, at }, opening = false) {
  const result = inspect(root, git, opening)
  // These leave other worktrees alone, so they need not wait for them. The window keeps what it has.
  if (!['stage', 'unstage', 'commit'].includes(action)) result.others = await others(result.trees, git)
  if (result.root !== root) return result
  if (path) {
    result.preview = attempt(() => detail({ root: at || root, action: kind, path, side }, git))
    if (kind === 'file') result.markup = preview(path, result.preview, side === 'staged' ? null : at || root)
  }
  return result
}

try {
  // Writes arrive in a file, because a long list of paths does not fit on a command line.
  const [source, file] = process.argv.slice(2)
  const request = JSON.parse(source === '--file' ? readFileSync(file, 'utf8') : Buffer.from(source, 'base64').toString())

  if (request.action === 'add-apps') {
    const { addToApps } = await import('./apps.mjs')
    respond({ message: addToApps() })
  } else if (request.action === 'add-claude') {
    const { addToClaude } = await import('./claude.mjs')
    respond({ message: addToClaude() })
  } else if (request.action === 'add-codex') {
    const { addToCodex } = await import('./codex.mjs')
    const { root } = repository(request.root, request.git)
    if (root !== request.root) throw Error('Repository changed. Reopen it before adding GitPal.')
    respond({ message: addToCodex(root) })
  } else if (request.action === 'scan') respond(discover(request.root))
  else if (['stage', 'unstage', 'commit', 'switch', 'fetch', 'pull', 'push', 'remove', 'discard'].includes(request.action)) {
    let result
    try { result = write(request, request.git) }
    catch (error) { result = { error: error.message } }
    // The write stands even if this read fails. The window then refreshes by itself.
    // After "trash" it moves the file at once, so do not spend time on reading.
    try { if (!result.trash) result.fresh = await refresh(request) } catch {}
    respond(result)
  } else if (request.action === 'inspect' || request.action === 'refresh') respond(await refresh(request, request.action === 'inspect'))
  else if (request.action === 'theme') respond((await import('./theme.mjs')).readTheme(request.path))
  else if (request.action === 'themes') respond((await import('./themes.mjs')).discoverThemes())
  else if (request.action === 'background') {
    const file = request.path
    if (!isAbsolute(file) || /^[\\/]{2}/.test(file) || !/\.(png|jpe?g|webp)$/i.test(file)) {
      throw Error('Choose a local PNG, JPEG or WebP image.')
    }
    // The picker may return an alias for a local parent (e.g. /var on macOS).
    const folder = realpathSync.native(dirname(file))
    if (/^[\\/]{2}/.test(folder)) throw Error('Choose a local image.')
    respond(preview(basename(file), '', folder))
  }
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
