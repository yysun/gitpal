// Inspect the caller through a fixed Git executable. Reads never run repository helpers.
// Only write(), at the end, uses the repository's own filters and hooks.
import { execFile, execFileSync, spawnSync } from 'node:child_process'
import { promisify } from 'node:util'
import { reminders } from './reminders.mjs'
import { tmpdir } from 'node:os'
import { fileURLToPath } from 'node:url'
import { chmodSync, existsSync, realpathSync, lstatSync, readFileSync, opendirSync, mkdtempSync, openSync, closeSync, rmSync } from 'node:fs'
import { join, dirname, isAbsolute, resolve, delimiter, relative, parse } from 'node:path'

export function supported(platform = process.platform, arch = process.arch) {
  if (platform === 'win32' && arch === 'x64') return
  if (platform === 'darwin' && ['arm64', 'x64'].includes(arch)) return
  throw Error('Use Windows x64 or macOS Intel/Apple Silicon with native Node.js 22+.')
}

export function findGit(paths = process.env.PATH ?? '', cwd = process.cwd()) {
  let boundary = realpathSync.native(cwd)
  while (!existsSync(join(boundary, '.git')) && dirname(boundary) !== boundary) boundary = dirname(boundary)
  if (dirname(boundary) === boundary) boundary = realpathSync.native(cwd)
  for (const dir of paths.split(delimiter)) {
    if (!isAbsolute(dir) || /(^|[\\/])node_modules([\\/]|$)/i.test(dir)) continue
    const file = join(dir, process.platform === 'win32' ? 'git.exe' : 'git')
    if (!existsSync(file)) continue
    const candidate = realpathSync.native(file)
    const path = relative(boundary, candidate)
    if (isAbsolute(path) || /^\.\.([\\/]|$)/.test(path)) return candidate
  }
  throw Error('Install Git and add it to PATH, then retry.')
}

// Pass the root when Git already named it, as it does for listed worktrees.
export function repository(cwd, git, root = '') {
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !/^GIT_/i.test(key)))
  env.LC_ALL = 'C'
  env.GIT_OPTIONAL_LOCKS = '0'
  env.GIT_NO_LAZY_FETCH = '1'
  const options = ['--no-pager', '--literal-pathspecs', '-C', resolve(cwd), '-c', 'core.fsmonitor=false', '-c', 'core.hooksPath=' + dirname(git),
    '-c', 'diff.autoRefreshIndex=false', '-c', 'color.ui=false', '-c', 'core.quotePath=false']
  const limits = { cwd: dirname(git), env, windowsHide: true, timeout: 30000, maxBuffer: 16 * 1024 * 1024 }
  function bytes(...args) {
    return execFileSync(git, [...options, ...args], { ...limits, stdio: 'pipe' })
  }
  // The same without waiting for it.
  async function later(...args) {
    return (await promisify(execFile)(git, [...options, ...args], limits)).stdout
  }
  function run(...args) {
    return bytes(...args).toString('utf8').replace(/\r?\n$/, '')
  }
  if (!root) try { root = realpathSync.native(run('rev-parse', '--show-toplevel')) }
  catch (error) { throw Error('Run inside a Git worktree with Git installed. ' + (error.stderr || error.message), { cause: error }) }

  options.push('-C', root)
  // A status scan can otherwise invoke a configured clean or process filter.
  const keys = run('config', '-z', '--name-only', '--list').split('\0')
  for (const key of keys) {
    if (/^filter\..+\.(clean|process)$/i.test(key)) options.push('-c', key + '=')
    if (/^filter\..+\.required$/i.test(key)) options.push('-c', key + '=false')
  }
  return { root, run, bytes, later, hasRemote: keys.some(key => /^remote\..+\.url$/i.test(key)) }
}

// Name the branches, remote branches and tags in a full decoration.
function labels(decoration) {
  const kinds = [['refs/heads/', 'branch'], ['refs/remotes/', 'remote'], ['tag: refs/tags/', 'tag']]
  return decoration.split(', ').flatMap(entry => {
    const ref = entry.replace(/^HEAD -> /, '')
    const match = kinds.find(([prefix]) => ref.startsWith(prefix))
    if (!match || (match[1] === 'remote' && /^refs\/remotes\/[^/]+\/HEAD$/.test(ref))) return []
    return [{ name: ref.slice(match[0].length), kind: match[1] }]
  })
}

// Git can print a parent first when dates tie or a clock was wrong. Lift each
// child above its parent here. Asking Git to sort can walk the whole history.
function childrenFirst(commits) {
  const children = new Map(commits.map(c => [c.oid, []]))
  for (const c of commits) for (const parent of c.parents) children.get(parent)?.push(c)
  const placed = new Set()
  const place = c => {
    if (placed.has(c)) return
    children.get(c.oid).forEach(place)
    placed.add(c)
  }
  commits.forEach(place)
  return [...placed]
}

// The branch that a detached worktree is rebasing, or nothing.
function rebasing(path) {
  const read = file => { try { return readFileSync(file, 'utf8').trim() } catch { return '' } }
  const link = join(path, '.git')
  const dir = resolve(path, read(link).match(/^gitdir: (.+)/)?.[1] ?? link)
  return (read(join(dir, 'rebase-merge', 'head-name')) || read(join(dir, 'rebase-apply', 'head-name'))).replace(/^refs\/heads\//, '')
}

// The worktrees of this repository in Git's order. Skip those whose folder was deleted.
function worktrees(root, run) {
  const trees = run('worktree', 'list', '--porcelain').split(/\n\n/).map((block, index) => {
    const lines = block.split('\n')
    const value = key => lines.find(line => line.startsWith(key + ' '))?.slice(key.length + 1) ?? ''
    return { path: value('worktree'), head: value('HEAD'), branch: value('branch').replace(/^refs\/heads\//, ''), detached: lines.includes('detached'), current: false,
      linked: index > 0, locked: lines.some(line => /^locked( |$)/.test(line)),
      gone: lines.some(line => /^prunable( |$)/.test(line)) }
  })
  const real = path => { try { return realpathSync.native(path) } catch { return path } }
  // A submodule's main worktree is listed by its Git directory, so it can match no path.
  const open = trees[Math.max(0, trees.findIndex(tree => real(tree.path) === root))]
  Object.assign(open, { path: root, current: true })
  // Tools often give every worktree the same folder name. Add the parent to those.
  const name = (tree, parts = 1) => tree.path.split(/[\\/]/).slice(-parts).join('/')
  const listed = trees.filter(tree => tree.current || (!tree.gone && tree.head))
  const visible = listed.map(({ gone, ...tree }) => ({ ...tree, rebasing: tree.detached ? rebasing(tree.path) : '',
    name: name(tree, listed.filter(t => name(t) === name(tree)).length > 1 ? 2 : 1) }))
  return { trees: visible, prunable: trees.some(tree => tree.gone && !tree.current) }
}

// Recent commits of every local branch and worktree, and those waiting to be pulled from
// the given upstreams, always including HEAD's newest 100.
// Before the first commit on a branch there is no HEAD to add.
function recent(run, head, trees, upstreams) {
  const found = new Map()
  const tips = [...new Set(trees.filter(tree => tree.detached && !tree.current).map(tree => tree.head))]
  const all = ['-200', '--ignore-missing', '--branches', ...upstreams, ...tips]
  for (const range of head ? [[...all, head], ['-100', head]] : [all]) {
    const log = run('log', ...range, '-z', '--no-show-signature', '--no-notes', '--decorate=full',
      '--no-patch', '--format=%H%x00%cs%x00%s%x00%an%x00%P%x00%D', '--').split('\0')
    for (let i = 0; i + 5 < log.length; i += 6) {
      const [oid, date, subject, author, parents, refs] = log.slice(i, i + 6)
      if (found.has(oid)) continue
      const known = parents.split(' ').filter(Boolean)
      // Git hides the parents where a shallow clone stops. Name one that is
      // never listed, so the commit does not look like the first.
      if (!known.length && refs.split(', ').includes('grafted')) known.push('shallow')
      found.set(oid, { oid, date, subject, author, parents: known, refs: [...labels(refs),
        ...trees.filter(tree => tree.head === oid && !tree.current).map(tree => ({ name: tree.name, kind: 'worktree' }))] })
    }
  }
  return childrenFirst([...found.values()])
}

// What Git is in the middle of, and the message it prepared. A merge resolved to our side
// lists no files but still waits for its commit. A rebase must not get a plain one.
function progress(run) {
  const [merge, pick, revert, rebase, apply, message] = run('rev-parse', '--path-format=absolute',
    ...['MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD', 'rebase-merge', 'rebase-apply', 'MERGE_MSG'].flatMap(name => ['--git-path', name]))
    .split(/\r?\n/).map(path => existsSync(path) && path)
  const operation = rebase || apply ? 'rebase' : merge ? 'merge' : pick || revert ? 'pick' : ''
  return { operation, message: operation !== 'rebase' && message
    ? readFileSync(message, 'utf8').split(/\r?\n/).filter(line => !line.startsWith('#')).join('\n').trim() : '' }
}

// The uncommitted files of the other worktrees, a few read at a time. One that cannot be read
// is listed without files.
export async function others(trees, git) {
  const waiting = trees.filter(tree => !tree.current).map((tree, index) => ({ tree, index }))
  const result = []
  const work = async () => {
    for (let next; (next = waiting.shift());) {
      const { tree, index } = next
      const title = tree.branch || tree.name
      try {
        const root = realpathSync.native(tree.path)
        const text = await repository(root, git, root).later('status', '--porcelain=v1', '-z',
          '--no-renames', '--ignore-submodules=all', '--untracked-files=all')
        result[index] = { root, title, failed: false, working: statuses(text.split('\0')) }
      } catch { result[index] = { root: tree.path, title, failed: true, working: [] } }
    }
  }
  await Promise.all([work(), work(), work(), work()])
  return result
}

const statuses = entries => entries.filter(Boolean).map(line => [line.slice(3), line.slice(0, 2).replaceAll(' ', '.')])

// Whether another worktree has uncommitted changes. If Git cannot tell, assume it has.
function edited(path, git) {
  try {
    return repository(path, git, path).run('status', '--porcelain=v1', '--ignore-submodules=all', '--untracked-files=normal') !== ''
  } catch { return true }
}

export function inspect(cwd, git = findGit(undefined, cwd), opening = true) {
  const { root, run, hasRemote } = repository(cwd, git)
  const [header, ...entries] = run('status', '--porcelain=v1', '-z', '--branch', '--no-renames',
    '--ignore-submodules=all', '--no-ahead-behind', '--untracked-files=all').split('\0')
  const working = statuses(entries)
  const unborn = header.startsWith('## No commits yet on ') || header.startsWith('## Initial commit on ')
  const branch = header.replace(/^## (No commits yet on |Initial commit on )?/, '').split('...')[0]
  const head = unborn ? '' : run('rev-parse', '--verify', 'HEAD^{commit}')
  const { trees, prunable } = worktrees(root, run)
  // Get every branch's comparison in one Git call, including tips outside the graph.
  const refs = run('for-each-ref', '--sort=-committerdate',
    '--format=%(refname)%09%(upstream)%09%(upstream:track,nobracket)%09%(upstream:remotename)%09%(upstream:remoteref)%09%(objectname)%09%(symref)%09%(committerdate:unix)',
    'refs/heads/', 'refs/remotes/origin/HEAD')
  let destination = null
  const comparisons = Object.create(null)
  const tips = new Map()
  let base = ''
  for (const line of refs.split('\n').filter(Boolean)) {
    const [full, upstream, counts, remote, ref, oid, target, date] = line.split('\t')
    if (full === 'refs/remotes/origin/HEAD') { base = target.replace(/^refs\/remotes\/origin\//, ''); continue }
    const name = full.slice('refs/heads/'.length)
    tips.set(name, { upstream, gone: counts === 'gone', oid, date: Number(date), remote, ref })
    if (name === branch && remote && remote !== '.' && ref.startsWith('refs/heads/')) {
      destination = { remote, ref }
    }
    if (upstream && counts !== 'gone') comparisons[name] = {
      behind: Number(counts.match(/behind (\d+)/)?.[1] ?? 0),
      ahead: Number(counts.match(/ahead (\d+)/)?.[1] ?? 0)
    }
  }
  base ||= ['main', 'master'].find(name => tips.has(name)) ?? ''
  const branches = [...tips.keys()]
  const tracking = comparisons[branch] ?? null
  const incoming = new Set(branches.filter(name => comparisons[name]?.behind).map(name => tips.get(name).upstream))
  const commits = recent(run, head, trees, incoming)
  const label = unborn ? branch + ' · unborn' :
    (branch === 'HEAD (no branch)' ? 'Detached HEAD' : branch) + ' · ' + head.slice(0, 10)
  const history = commits.map(c => c.oid.slice(0, 8) + '   ' + c.date + '   ' + c.subject + '   ·   ' + c.author).join('\n')
  const status = working.map(([path, code]) => code + '  ' + path).join('\n')
  const files = [...new Set(run('ls-files', '-z', '--cached', '--others', '--exclude-standard').split('\0').filter(Boolean))].sort()
  const result = { root, label, head, ...progress(run), history, status, commits, trees, base, branches, comparisons, tracking, destination, hasRemote, working, files }
  result.reminders = reminders(result, run, branch, tips, base, prunable, path => edited(path, git))
  if (opening) result.watchDirs = watchRoots(root, run)
  return result
}

export function watcherPath() {
  supported()
  const name = process.platform === 'win32' ? 'watch-win32-x64.exe' : 'watch-darwin-' + process.arch
  const file = fileURLToPath(new URL(name, import.meta.url))
  const stat = lstatSync(file)
  if (!stat.isFile()) throw Error('Expected bundled watcher at ' + file)
  // npm tarballs packed on Windows can lose the executable bit.
  if (process.platform === 'darwin' && !(stat.mode & 0o100)) chmodSync(file, 0o755)
  return file
}

// Linked worktrees can keep both HEAD and shared refs outside the visible tree.
function watchRoots(root, run) {
  const dirs = [root]
  for (const flag of ['--git-common-dir', '--git-dir']) {
    const dir = realpathSync.native(run('rev-parse', '--path-format=absolute', flag))
    if (!dirs.some(parent => {
      const path = relative(parent, dir)
      return !isAbsolute(path) && !/^\.\.([\\/]|$)/.test(path)
    })) dirs.push(dir)
  }
  return dirs
}

const limit = 512 * 1024
const tooLarge = 'File exceeds 512 KiB preview limit'

// The parts of a listed path, which has to stay inside the repository.
function segments(path) {
  const parts = path.split('/')
  if (parts.some(part => !part || part === '.' || part === '..' || /^\.git$/i.test(part) ||
      (process.platform === 'win32' && /[\\:]/.test(part)))) throw Error('Invalid file path')
  return parts
}

// Local text, or a note about why there is none.
function local(root, path) {
  if (realpathSync.native(root) !== root) throw Error('Repository location changed. Reopen the repository.')
  let file = root
  for (const part of segments(path)) {
    file = join(file, part)
    if (lstatSync(file).isSymbolicLink()) return { note: 'Symbolic link · preview disabled' }
  }
  const stat = lstatSync(file)
  if (!stat.isFile()) return { note: 'Not a regular file' }
  if (stat.size > limit) return { note: tooLarge }
  const bytes = readFileSync(file)
  return bytes.includes(0) ? { note: 'Binary file' } : { text: bytes.toString('utf8') }
}

const quiet = ['--no-ext-diff', '--no-textconv', '--no-renames', '--ignore-submodules=all']

// Staged and unstaged edits together, against HEAD. A file that HEAD lacks is all additions.
function localDiff(root, path, git) {
  const { run } = repository(root, git)
  let known = ''
  try { known = run('ls-tree', '--name-only', 'HEAD', '--', path) } catch { /* no commits yet */ }
  return known ? run('diff', ...quiet, 'HEAD', '--', path) || 'No changes' : additions(root, path)
}

// A file that Git does not know yet.
function additions(root, path) {
  const { text, note } = local(root, path)
  if (note) return note
  const lines = text.split('\n')
  if (lines.at(-1) === '') lines.pop()
  return ['new file', `@@ -0,0 +1,${lines.length} @@`, ...lines.map(line => '+' + line)].join('\n')
}

function committedText(run, oid, path) {
  const blob = oid + ':' + path
  let size
  try { size = Number(run('cat-file', '-s', blob)) } catch { return oid === ':0' ? 'This file is not in the index' : 'This commit has no such file' }
  if (size > limit) return tooLarge
  const text = run('cat-file', 'blob', blob)
  return text.includes('\0') ? 'Binary file' : text
}

// Capture referenced image blobs with the document, before the index can
// change between browser requests. Keep binary bytes intact, including newlines.
export function pageSnapshot({ root, path, oid, side, git }) {
  const revision = side === 'staged' ? ':0' : oid
  if (revision !== ':0' && !/^(?:[a-f0-9]{40}|[a-f0-9]{64})$/.test(revision)) throw Error('Invalid revision')
  const { run, bytes } = repository(root, git)
  const text = committedText(run, revision, path)
  let remaining = 8 * 1024 * 1024, attempts = 64
  function image(name) {
    if (--attempts < 0 || remaining <= 0) return
    const blob = revision + ':' + name
    try {
      if (Number(run('cat-file', '-s', blob)) > remaining) return
      const data = bytes('cat-file', 'blob', blob)
      remaining -= data.length
      return data
    } catch { return undefined }
  }
  return { text, image }
}

const shortPatch = text => text.length > limit ? 'Patch exceeds preview limit' : text

// Without a commit, read the working tree.
export function detail({ root, action, path, oid, side }, git) {
  // Commit compares one half: HEAD to the index, or the index to the file.
  if (side) {
    const { run } = repository(root, git)
    const staged = side === 'staged'
    if (action === 'file' && staged) return { text: committedText(run, ':0', path) }
    if (action === 'diff') {
      if (!staged && !run('ls-files', '--', path)) return { text: shortPatch(additions(root, path)) }
      return { text: shortPatch(run('diff', ...staged ? ['--cached'] : [], ...quiet, '--', path)) || `No ${staged ? 'staged' : 'unstaged'} changes` }
    }
  }
  if (!oid && action === 'file') {
    const { text, note } = local(root, path)
    return { text: note ?? text }
  }
  if (!oid && action === 'diff') return { text: shortPatch(localDiff(root, path, git)) }
  if (!/^(?:[a-f0-9]{40}|[a-f0-9]{64})$/.test(oid)) throw Error('Invalid revision')
  const { run } = repository(root, git)
  if (action === 'file') return { text: committedText(run, oid, path) }
  const args = ['show', '--format=', '--no-show-signature', '--no-notes', '--diff-merges=first-parent', '--root', ...quiet]
  if (action === 'changes') {
    const fields = run(...args, '--name-status', '-z', oid, '--').split('\0')
    const changes = []
    for (let i = 0; i + 1 < fields.length; i += 2) changes.push([fields[i + 1], fields[i]])
    return { changes }
  }
  if (action !== 'diff') throw Error('Unknown action')
  return { text: shortPatch(run(...args, '--patch', oid, '--', path)) || 'No patch available' }
}

export function initial(cwd, git) {
  try {
    // The first refresh adds the other worktrees, so they do not hold up the window.
    return { ...inspect(cwd, git), others: [] }
  }
  catch (error) {
    if (!/^fatal: not a git repository \(or /.test(error.cause?.stderr)) throw error
    return { root: realpathSync.native(cwd), chooser: true, label: 'Open a repository',
      working: [], commits: [], trees: [], files: [], history: '', status: '' }
  }
}

// Only enumerate the selected tree. Never run Git until the user chooses a candidate.
export function discover(folder, budget = 50000) {
  const queue = [realpathSync.native(folder)]
  const roots = []
  let partial = false
  for (let i = 0; i < queue.length; i++) {
    const dir = queue[i]
    let stream
    try {
      if (lstatSync(dir).isSymbolicLink()) continue
      stream = opendirSync(dir)
      for (let entry; (entry = stream.readSync());) {
        if (--budget < 0) return { roots, partial: true }
        if (entry.isSymbolicLink()) continue
        if (entry.name === '.git' && (entry.isFile() || entry.isDirectory())) roots.push(dir)
        else if (entry.isDirectory() && entry.name !== 'node_modules') queue.push(join(dir, entry.name))
      }
    } catch {
      partial = true
    } finally { stream?.closeSync() }
  }
  return { roots, partial }
}


// Staging and committing must honor clean filters (Git LFS, encryption), hooks and
// signing, so this runs Git as a terminal would. It can execute repository code.
function change(run, git, root, input, args, timeout = 5 * 60000, automatic = false) {
  // Git exports pathspec modes and -c options to hooks, where they change what a hook sees.
  const local = new Set(run('rev-parse', '--local-env-vars').split(/\r?\n/))
  // npx describes its own run in npm_ variables, which would mislead hooks.
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) =>
    !local.has(key) && !/^(npm_|GIT_(LITERAL|GLOB|NOGLOB|ICASE)_PATHSPECS$|GIT_OPTIONAL_LOCKS$)/.test(key)))
  env.GIT_TERMINAL_PROMPT = '0'
  if (automatic) {
    env.GCM_INTERACTIVE = 'never'
    env.GIT_ASKPASS = ''
    env.SSH_ASKPASS_REQUIRE = 'never'
  }
  const executable = writerGit(run, git)
  // A file, because a pipe stays open for as long as anything a hook left running.
  const dir = mkdtempSync(join(tmpdir(), 'gitpal-'))
  try {
    const output = openSync(join(dir, 'output'), 'w')
    const result = spawnSync(executable, args, { cwd: root, env, input, windowsHide: true, stdio: ['pipe', output, output], timeout })
    closeSync(output)
    return { ...result, text: readFileSync(join(dir, 'output'), 'utf8').trim().slice(-4000) }
  } finally {
    // Windows cannot delete a file that a hook's leftover process holds. Git's result matters more.
    try { rmSync(dir, { recursive: true, force: true }) } catch {}
  }
}

// Git for Windows ships a launcher. Timing out just the launcher leaves Git free
// to commit after we have checked HEAD and told the user nothing was recorded.
function writerGit(run, git) {
  if (process.platform !== 'win32') return git
  const helpers = run('--exec-path')
  if (!isAbsolute(helpers)) return git
  const binary = join(helpers, '..', '..', 'bin', 'git.exe')
  if (!existsSync(binary)) return git
  const candidate = realpathSync.native(binary)
  const path = relative(dirname(dirname(git)), candidate)
  return isAbsolute(path) || /^\.\.([\\/]|$)/.test(path) ? git : candidate
}

function outcome({ status, error, text }) {
  if (error?.code === 'ETIMEDOUT') throw Error('Git did not finish within five minutes. Check the repository before you retry.\n' + text)
  if (error && status === null) throw error
  if (status !== 0) throw Error(text || 'Git stopped without an explanation.')
}

const branchOf = label => label.slice(0, label.lastIndexOf(' · '))

// Act only on what the window listed. Another program can change the repository meanwhile.
// Answers with a question when the user has to decide, or a notice about a finished commit.
export function write({ root, action, paths = [], message, staged, label, head, branch, anyway, destination, automatic, cleanup, seen: asked, trashed }, git, timeout) {
  if (realpathSync.native(root) !== root) throw Error('Repository location changed. Reopen the repository.')
  if (paths.some(path => typeof path !== 'string' || !path || path.includes('\0'))) throw Error('Invalid file path')
  const { run } = repository(root, git)
  // Agents lock the index briefly. Wait before any check, so that a commit sees what they staged.
  const lock = run('rev-parse', '--path-format=absolute', '--git-path', 'index.lock')
  for (let i = 0; i < 20 && existsSync(lock); i++) Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 50)
  // Once a discarded file has left, Git itself reports the lock if it still needs the index.
  if (existsSync(lock) && !trashed) throw Error('Nothing was changed, because another program is using this repository. Try again when it ends. If none is running, delete ' + lock)
  const act = (input, args, limit) => change(run, git, root, input, args, limit, automatic)
  const names = (...args) => {
    const fields = run('diff', '--cached', '--name-status', '-z', '--no-renames', '--ignore-submodules=none', ...args).split('\0')
    return fields.flatMap((field, i) => i % 2 || i + 1 >= fields.length ? [] : [[fields[i + 1], field]])
  }
  if (action === 'remove') {
    const item = inspect(root, git, false).reminders.find(item => item.action === 'Remove' &&
      item.path === cleanup?.path && item.branch === cleanup.branch && item.head === cleanup.head && item.base === cleanup.base)
    if (!item) throw Error('Nothing was removed. The worktree has edits, or it changed since the reminder. Check ' + (cleanup?.path ?? 'it') + ' first.')
    const target = repository(item.path, git)
    const common = read => realpathSync.native(read('rev-parse', '--path-format=absolute', '--git-common-dir'))
    if (target.root !== realpathSync.native(item.path) || common(target.run) !== common(run) ||
        target.run('symbolic-ref', 'HEAD') !== 'refs/heads/' + item.branch || progress(target.run).operation)
      throw Error('The worktree changed or has an operation in progress. Check it before removing it.')
    const entries = target.run('status', '--porcelain=v1', '-z', '--untracked-files=normal',
      '--ignored=matching', '--ignore-submodules=none').split('\0').filter(Boolean)
    if (entries.some(entry => !entry.startsWith('!! ')))
      throw Error('Nothing was removed. Review changes or untracked files in ' + item.path + ' first.')
    const ignored = entries.map(entry => entry.slice(3))
    if (ignored.length && JSON.stringify(ignored) !== JSON.stringify(cleanup.ignored)) {
      const summary = ignored.slice(0, 5).join('\n') + (ignored.length > 5 ? '\n… and ' + (ignored.length - 5) + ' more' : '')
      return { ignored, question: 'Removing ' + item.path + ' will also permanently delete ignored files and folders, including their contents:\n\n' +
        summary + '\n\nRemove this worktree and local branch ' + item.branch + (cleanup.alsoRemote ? ', and the branch on ' + item.remote?.name + ',' : '') + ' anyway?' }
    }
    // Delete the remote branch first. If that fails, everything is still here to try again.
    const { remote } = item
    if (cleanup.alsoRemote) {
      if (!remote || remote.oid !== cleanup.remote?.oid || remote.ref !== cleanup.remote.ref || remote.name !== cleanup.remote.name)
        throw Error('Nothing was removed. The remote branch changed. Review the updated reminders.')
      try {
        outcome(act('', ['-c', 'remote.' + remote.name + '.mirror=false', 'push', '--no-follow-tags', '--recurse-submodules=no',
          '--force-with-lease=' + remote.ref + ':' + remote.oid, '--', remote.name, ':' + remote.ref], timeout))
      } catch (error) {
        throw Error('Nothing was removed. Could not delete ' + item.branch + ' on ' + remote.name + '.\n' + error.message)
      }
    }
    outcome(act('', ['worktree', 'remove', '--', item.path]))
    try {
      const ref = 'refs/heads/' + item.branch
      if (run('rev-parse', '--verify', ref) !== item.head) throw Error('The branch tip changed.')
      run('merge-base', '--is-ancestor', item.head, 'refs/heads/' + item.base)
      // Without its remote branch, -d compares with HEAD, which can be on another branch. The line above checked the base.
      outcome(act('', ['branch', cleanup.alsoRemote ? '-D' : '-d', '--', item.branch]))
    } catch (error) {
      throw Error('Worktree removed. Could not delete local branch ' + item.branch + '.\n' + error.message)
    }
    return {}
  }
  if (action === 'fetch') {
    if (!run('remote')) throw Error('No remote is configured for this repository.')
    const args = ['fetch', '--no-recurse-submodules']
    // Forget branches deleted on the remote, and follow tags that moved there. A mirror fetches
    // straight into local branches or tags, where this would replace or delete the user's own.
    let specs = ''
    try { specs = run('config', '--get-regexp', '^remote\\..*\\.fetch$') } catch {} // none configured
    if (specs.split('\n').every(line => !line || line.includes(' ^') || /:refs\/remotes\/[^:]*$/.test(line))) {
      args.push('--prune')
      // Not in the background, where it could undo a tag that was just moved here but not pushed yet.
      if (!automatic) args.push('--tags', '--force')
    }
    if (automatic) args.push('--all', '--no-write-fetch-head', '--no-auto-maintenance')
    outcome(act('', args, automatic ? 30000 : timeout))
    return {}
  }
  if (action === 'push' || action === 'pull') {
    const current = inspect(root, git, false)
    const target = current.destination
    const counts = current.tracking
    if (!target || !counts || current.head !== head || current.label !== label ||
        target.remote !== destination?.remote || target.ref !== destination?.ref ||
        (action === 'push' ? !counts.ahead || counts.behind : !counts.behind || counts.ahead)) {
      throw Error('The branch or upstream changed. Check the updated counts and try again.')
    }
    if (current.operation) throw Error('Finish the current Git operation before you ' + action + '.')
    const { remote, ref } = target
    if (action === 'pull') {
      outcome(act('', ['pull', '--ff-only', '--no-rebase', '--no-autostash', '--no-recurse-submodules', '--', remote, ref], timeout))
    } else {
      // Send only the confirmed commit to its tracked branch, regardless of push.default.
      outcome(act('', ['-c', 'remote.' + remote + '.mirror=false', 'push', '--no-follow-tags',
        '--recurse-submodules=no', '--', remote, head + ':' + ref], timeout))
    }
    return {}
  }
  if (action === 'switch') {
    const current = inspect(root, git, false)
    if (current.label !== label || current.head !== head || !current.branches.includes(branch)) {
      throw Error('The branch list or HEAD changed. Choose a branch again.')
    }
    outcome(act('', ['switch', '--no-guess', '--no-overwrite-ignore', '--', branch]))
    return {}
  }
  if (action === 'stage') return stage(root, run, act, paths, anyway)
  if (action === 'discard') return discard(root, run, act, paths[0], asked, trashed)
  if (action === 'unstage') {
    if (paths.length) outcome(act(paths.join('\0'), ['--literal-pathspecs', 'reset', '--quiet', ...FROM_INPUT]))
    return {}
  }
  if (action !== 'commit') throw Error('Unknown action')

  if (!message?.trim()) throw Error('Enter a commit message.')
  const current = inspect(root, git, false)
  if (current.head !== head || current.label !== label) {
    throw Error('Nothing was committed. You saw ' + label + ', but the repository is now at ' + current.label + '.')
  }
  if (current.operation === 'rebase') throw Error('Nothing was committed. Finish the rebase in a terminal.')
  const text = pairs => pairs.map(([path, code]) => code + ' ' + path)
  const [now, seen] = [text(names()), text(staged)]
  const differ = [...now.filter(x => !seen.includes(x)), ...seen.filter(x => !now.includes(x))]
  if (differ.length) {
    throw Error('Nothing was committed. What is staged differs from the list you saw:\n' + differ.slice(0, 20).join('\n') +
      '\n\nReview the list and try again. Submodules are not listed, so commit those from a terminal.')
  }
  if (paths.length) stage(root, run, act, paths, true)
  const listed = new Set([...staged.map(([path]) => path), ...paths])
  let ref = ''
  try { ref = run('symbolic-ref', '--quiet', 'HEAD') } catch {} // detached
  // No global options here. Git would pass them on to hooks.
  const result = act(message, ['commit', '--quiet', '--cleanup=whitespace', '--file=-'], timeout)
  let commit = '', parent = ''
  // A first commit that failed leaves no HEAD to read.
  try { [commit, parent = ''] = run('rev-list', '--max-count=1', '--parents', 'HEAD').split(' ') } catch {}
  if (result.status !== 0) {
    // Git can be stopped after it recorded the commit, and another program can commit meanwhile.
    // Call it a failure only if HEAD and the branch are known not to have moved.
    const late = result.error?.code === 'ETIMEDOUT' ? 'Git did not finish in time, so it was stopped.' : ''
    let same = false
    try { same = commit === head && (!ref || run('for-each-ref', '--format=%(objectname)', ref) === head) } catch {}
    if (!same) {
      throw Error('Check the repository before you retry. ' + (late || 'Git reported a problem.') + (commit !== head && commit ?
        ' HEAD moved to ' + commit.slice(0, 8) + ', so your commit may have been recorded.' :
        ' GitPal could not find out whether your commit was recorded.') + '\n' + result.text)
    }
    if (late) throw Error(late + ' No commit was recorded.\n' + result.text)
  }
  outcome(result)
  const recorded = commit !== head && parent === head
  // From here on the commit exists, so a failed check must not look like a failed commit.
  try { return compare() } catch (error) {
    return { notice: 'The commit was recorded, but GitPal could not check it:\n' + error.message }
  }
  function compare() {
    const after = inspect(root, git, false)
    const notes = []
    if (branchOf(after.label) !== branchOf(label)) notes.push('The branch changed while Git was committing. The repository is now at ' + after.label + '.')
    if (recorded) {
      const fields = run('diff-tree', '-r', '-z', '--name-only', '--no-commit-id', '--no-renames', '--root', ...(parent ? [parent, commit] : [commit]))
      const extra = fields.split('\0').filter(path => path && !listed.has(path))
      if (extra.length) notes.push('The commit also contains files that were not in the list:\n' + extra.slice(0, 20).join('\n'))
    }
    return notes.length ? { notice: notes.join('\n\n') } : {}
  }
}

const FROM_INPUT = ['--pathspec-from-file=-', '--pathspec-file-nul']

function stage(root, run, act, paths, anyway) {
  // Git stages a nested repository as a bare link, which the status then hides.
  const kind = path => lstatSync(join(root, path), { throwIfNoEntry: false })
  const plain = paths.filter(path => {
    if (path.endsWith('/')) return false
    const entry = kind(path)
    // Git for Windows follows directory junctions, which Node reports as links.
    const directory = entry?.isDirectory() || (process.platform === 'win32' && entry?.isSymbolicLink())
    return !directory || !existsSync(join(root, path, '.git'))
  })
  if (paths.length && !plain.length) throw Error(paths[0] + ' is a repository of its own. Add it from a terminal if you want a submodule.')
  const entries = run('ls-files', '-z', '--stage').split('\0').filter(Boolean)
  const name = line => line.slice(line.indexOf('\t') + 1)
  const tracked = new Set(entries.map(name))
  if (!anyway) {
    const unmerged = new Set(entries.filter(line => /^\d+ \S+ [123]\t/.test(line)).map(name))
    const marked = plain.filter(path => unmerged.has(path) && kind(path)?.isFile() &&
      /^(<{7}|>{7}) /m.test(readFileSync(join(root, path), 'utf8')))
    if (marked.length) return { question: 'Are you sure you want to stage ' + (marked.length > 1 ? marked.length + ' files' : marked[0]) + ' with merge conflicts?' }
  }
  // Staging a file by name would otherwise take in a folder that replaced it, even ignored files.
  const known = plain.filter(path => tracked.has(path))
  const fresh = plain.filter(path => !tracked.has(path) && kind(path) && !kind(path).isDirectory())
  if (known.length) outcome(act(known.join('\0'), ['--literal-pathspecs', 'add', '--update', ...FROM_INPUT]))
  if (fresh.length) outcome(act(fresh.join('\0'), ['--literal-pathspecs', 'add', ...FROM_INPUT]))
  return {}
}

// One unstaged file as it is now: its status, index entry and file, and whether "git add -N" only announced it.
function unstaged(root, run, path) {
  let folder = root
  for (const part of segments(path).slice(0, -1)) {
    folder = join(folder, part)
    const stat = lstatSync(folder, { throwIfNoEntry: false })
    if (!stat) break
    if (!stat.isDirectory()) throw Error('A link or a file has taken the place of a folder in ' + path + '.')
  }
  // A file staged as deleted and then created again has two entries.
  const code = run('status', '--porcelain=v1', '-z', '--no-renames', '--ignore-submodules=all', '--untracked-files=all', '--', path)
    .split('\0').find(entry => entry.slice(3) === path && entry[1] !== ' ')?.slice(0, 2) ?? ''
  const index = run('ls-files', '-z', '--stage', '--', path).split('\0').filter(line => line.slice(line.indexOf('\t') + 1) === path).join('\0')
  const stat = lstatSync(join(root, path), { bigint: true, throwIfNoEntry: false })
  if (stat && !stat.isFile() && !stat.isSymbolicLink()) throw Error(path + ' is no longer a file.')
  const file = stat ? [stat.ino, stat.mode, stat.size, stat.mtimeNs, stat.ctimeNs].join(' ') : ''
  // The status calls an announced file deleted once it is gone, so ask the index.
  const announced = () => {
    const staged = run('diff', '--cached', '--name-status', '--no-renames', '--ignore-submodules=all', '--', path)
    if (staged) return staged.startsWith('D')
    try { return run('ls-tree', '--name-only', 'HEAD', '--', path) === '' } catch { return true } // no commits yet
  }
  return { code, index, file, added: index !== '' && announced() }
}

// Windows deletes for good, without asking, on a drive without a Recycle Bin.
export function recoverable(root, platform = process.platform) {
  return platform !== 'win32' || existsSync(join(parse(root).root, '$Recycle.Bin'))
}

// Three steps, because only the window can reach the Trash. First a question, then a last check before
// the window moves the file, then the staged version comes back. No step overwrites a file.
function discard(root, run, act, path, seen, trashed) {
  const bin = process.platform === 'win32' ? 'Recycle Bin' : 'Trash'
  let now
  try { now = unstaged(root, run, path) } catch (error) { throw Error((trashed ? '' : 'Nothing was discarded. ') + error.message) }
  const was = seen ? JSON.parse(seen) : now
  if (!trashed) {
    if (!now.code) throw Error('Nothing was discarded. ' + path + ' has no unstaged changes any more.')
    if (/U|AA|DD/.test(now.code)) throw Error('Nothing was discarded. ' + path + ' has a merge conflict.')
    if (now.file && !recoverable(root))
      throw Error('Nothing was discarded. This drive has no Recycle Bin, so the file could not be recovered.')
    if (!seen) return { seen: JSON.stringify(now), ...question() }
    if (JSON.stringify(now) !== seen) throw Error('Nothing was discarded. ' + path + ' changed after you were asked. Review it and try again.')
    if (now.file) return { trash: true }
  } else if (now.file && now.file === was.file) {
    // Windows can report success for a file that it left in place.
    return { kept: true, error: 'Nothing was discarded. The ' + bin + ' did not take ' + path + '.' }
  }
  if (!was.index) return {}
  if (was.added) {
    // Nothing was staged, so there is nothing to bring back.
    if (now.index === was.index) outcome(act(path, ['update-index', '--force-remove', '-z', '--stdin']))
    return {}
  }
  if (now.index !== was.index) throw Error('Another program changed the staged version of ' + path +
    ' meanwhile, so GitPal restored nothing. The version that should have come back is Git object ' + was.index.split(' ')[1] + '.')
  if (now.file) throw Error('Another program wrote ' + path + ' again meanwhile. GitPal left that version alone.')
  outcome(act(path, ['checkout-index', '-u', '-z', '--stdin']))
  const back = () => lstatSync(join(root, path), { throwIfNoEntry: false })
  if (!back()) throw Error('Git did not bring back ' + path + '.')
  // Git compares contents while file and index are equally new, and reading leaves filters off. That would
  // keep a file with a filter listed. Let Git look once more with filters, a second later. The file is back either way.
  try {
    if (unstaged(root, run, path).code) {
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1100)
      act('', ['--literal-pathspecs', 'status', '--porcelain', '--', path], 30000)
    }
  } catch {}
  return {}

  function question() {
    const version = now.code[0] === ' ' ? 'its last committed version' : 'its staged version'
    if (!now.file) return now.added
      ? { title: 'Remove from Changes?', yes: 'Remove', question: path + ' was never staged, and the file is already gone.' }
      : { title: 'Restore deleted file?', yes: 'Restore', question: path + ' will come back as ' + version + '.' }
    if (!now.index || now.added) return { title: 'Discard new file?', yes: 'Move to ' + bin, question: path + ' is new. It will move to the ' + bin + '.' }
    return { title: 'Discard changes?', yes: 'Discard', question: path + ' will go back to ' + version + '. The file with your edits will move to the ' + bin + '.' }
  }
}
