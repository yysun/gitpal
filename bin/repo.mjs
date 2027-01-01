// Inspect the caller through a fixed Git executable. Never run repository helpers.
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { chmodSync, existsSync, realpathSync, lstatSync, readFileSync, opendirSync } from 'node:fs'
import { join, dirname, isAbsolute, resolve, delimiter, relative } from 'node:path'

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

function repository(cwd, git) {
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !/^GIT_/i.test(key)))
  env.LC_ALL = 'C'
  env.GIT_OPTIONAL_LOCKS = '0'
  env.GIT_NO_LAZY_FETCH = '1'
  const options = ['--no-pager', '--literal-pathspecs', '-C', resolve(cwd), '-c', 'core.fsmonitor=false', '-c', 'core.hooksPath=' + dirname(git),
    '-c', 'diff.autoRefreshIndex=false', '-c', 'color.ui=false', '-c', 'core.quotePath=false']
  function run(...args) {
    return execFileSync(git, [...options, ...args], {
      cwd: dirname(git), env, windowsHide: true, encoding: 'utf8', stdio: 'pipe',
      timeout: 30000, maxBuffer: 16 * 1024 * 1024
    }).replace(/\r?\n$/, '')
  }
  let root
  try { root = realpathSync.native(run('rev-parse', '--show-toplevel')) }
  catch (error) { throw Error('Run inside a Git worktree with Git installed. ' + (error.stderr || error.message), { cause: error }) }

  options.push('-C', root)
  // A status scan can otherwise invoke a configured clean or process filter.
  for (const key of run('config', '-z', '--name-only', '--list').split('\0')) {
    if (/^filter\..+\.(clean|process)$/i.test(key)) options.push('-c', key + '=')
    if (/^filter\..+\.required$/i.test(key)) options.push('-c', key + '=false')
  }
  return { root, run }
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

// The worktrees of this repository in Git's order. Skip those whose folder was deleted.
function worktrees(root, run) {
  const trees = run('worktree', 'list', '--porcelain').split(/\n\n/).map(block => {
    const lines = block.split('\n')
    const value = key => lines.find(line => line.startsWith(key + ' '))?.slice(key.length + 1) ?? ''
    return { path: value('worktree'), head: value('HEAD'), branch: value('branch').replace(/^refs\/heads\//, ''), detached: lines.includes('detached'), current: false,
      gone: lines.some(line => /^prunable( |$)/.test(line)) }
  })
  const real = path => { try { return realpathSync.native(path) } catch { return path } }
  // A submodule's main worktree is listed by its Git directory, so it can match no path.
  const open = trees[Math.max(0, trees.findIndex(tree => real(tree.path) === root))]
  Object.assign(open, { path: root, current: true })
  // Tools often give every worktree the same folder name. Add the parent to those.
  const name = (tree, parts = 1) => tree.path.split(/[\\/]/).slice(-parts).join('/')
  const listed = trees.filter(tree => tree.current || (!tree.gone && tree.head))
  return listed.map(({ gone, ...tree }) => ({ ...tree,
    name: name(tree, listed.filter(t => name(t) === name(tree)).length > 1 ? 2 : 1) }))
}

// Recent commits of every local branch and worktree, always including HEAD's newest 100.
// Before the first commit on a branch there is no HEAD to add.
function recent(run, head, trees) {
  const found = new Map()
  const tips = [...new Set(trees.filter(tree => tree.detached && !tree.current).map(tree => tree.head))]
  const all = ['-200', '--ignore-missing', '--branches', ...tips]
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

export function inspect(cwd, git = findGit(undefined, cwd), opening = true) {
  const { root, run } = repository(cwd, git)
  const [header, ...entries] = run('status', '--porcelain=v1', '-z', '--branch', '--no-renames',
    '--ignore-submodules=all', '--no-ahead-behind', '--untracked-files=all').split('\0')
  const working = entries.filter(Boolean).map(line => [line.slice(3), line.slice(0, 2).replaceAll(' ', '.')])
  const unborn = header.startsWith('## No commits yet on ') || header.startsWith('## Initial commit on ')
  const branch = header.replace(/^## (No commits yet on |Initial commit on )?/, '').split('...')[0]
  const head = unborn ? '' : run('rev-parse', '--verify', 'HEAD^{commit}')
  const trees = worktrees(root, run)
  const commits = recent(run, head, trees)
  const label = unborn ? branch + ' · unborn' :
    (branch === 'HEAD (no branch)' ? 'Detached HEAD' : branch) + ' · ' + head.slice(0, 10)
  const history = commits.map(c => c.oid.slice(0, 8) + '   ' + c.date + '   ' + c.subject + '   ·   ' + c.author).join('\n')
  const status = working.map(([path, code]) => code + '  ' + path).join('\n')
  const files = [...new Set(run('ls-files', '-z', '--cached', '--others', '--exclude-standard').split('\0').filter(Boolean))].sort()
  const result = { root, label, head, history, status, commits, trees, working, files }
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

// Local text, or a note about why there is none.
function local(root, path) {
  if (realpathSync.native(root) !== root) throw Error('Repository location changed. Reopen the repository.')
  let file = root
  for (const part of path.split('/')) {
    if (!part || part === '.' || part === '..' || /^\.git$/i.test(part) ||
        (process.platform === 'win32' && /[\\:]/.test(part))) throw Error('Invalid file path')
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
  if (known) return run('diff', ...quiet, 'HEAD', '--', path) || 'No changes'
  const { text, note } = local(root, path)
  if (note) return note
  const lines = text.split('\n')
  if (lines.at(-1) === '') lines.pop()
  return ['new file', `@@ -0,0 +1,${lines.length} @@`, ...lines.map(line => '+' + line)].join('\n')
}

function committedText(run, oid, path) {
  const blob = oid + ':' + path
  let size
  try { size = Number(run('cat-file', '-s', blob)) } catch { return 'This commit has no such file' }
  if (size > limit) return tooLarge
  const text = run('cat-file', 'blob', blob)
  return text.includes('\0') ? 'Binary file' : text
}

const shortPatch = text => text.length > limit ? 'Patch exceeds preview limit' : text

// Without a commit, read the working tree.
export function detail({ root, action, path, oid }, git) {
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
  try { return inspect(cwd, git) }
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

