// Inspect the caller through a fixed Git executable. Never run repository helpers.
import { execFileSync } from 'node:child_process'
import { existsSync, realpathSync } from 'node:fs'
import { join, dirname, isAbsolute, resolve, delimiter, relative } from 'node:path'

export function supported(platform = process.platform, arch = process.arch) {
  if (platform === 'win32' && arch === 'x64') return
  if (platform === 'darwin' && ['arm64', 'x64'].includes(arch)) return
  throw Error('Use Windows x64 or macOS Intel/Apple Silicon with native Node.js 22+.')
}

export function findGit(paths = process.env.PATH ?? '', cwd = process.cwd()) {
  let boundary = resolve(cwd)
  while (!existsSync(join(boundary, '.git')) && dirname(boundary) !== boundary) boundary = dirname(boundary)
  if (dirname(boundary) === boundary) boundary = resolve(cwd)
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

export function inspect(cwd, git = findGit(undefined, cwd)) {
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !/^GIT_/i.test(key)))
  env.GIT_OPTIONAL_LOCKS = '0'
  env.GIT_NO_LAZY_FETCH = '1'
  const options = ['--no-pager', '-C', resolve(cwd), '-c', 'core.fsmonitor=false', '-c', 'core.hooksPath=' + dirname(git),
    '-c', 'color.ui=false', '-c', 'core.quotePath=false']
  function run(...args) {
    return execFileSync(git, [...options, ...args], {
      cwd: dirname(git), env, windowsHide: true, encoding: 'utf8', stdio: 'pipe',
      timeout: 30000, maxBuffer: 16 * 1024 * 1024
    }).replace(/\r?\n$/, '')
  }
  let root
  try { root = realpathSync.native(run('rev-parse', '--show-toplevel')) }
  catch (error) { throw Error('Run inside a Git worktree with Git installed. ' + (error.stderr || error.message)) }

  options.push('-C', root)
  // A status scan can otherwise invoke a configured clean or process filter.
  for (const key of run('config', '-z', '--name-only', '--list').split('\0')) {
    if (/^filter\..+\.(clean|process)$/i.test(key)) options.push('-c', key + '=')
    if (/^filter\..+\.required$/i.test(key)) options.push('-c', key + '=false')
  }
  const [oid, head, ...changes] = run('status', '--porcelain=v2', '--branch', '--ignore-submodules=all',
    '--no-ahead-behind', '--untracked-files=normal').split('\n')
  const unborn = oid === '# branch.oid (initial)'
  const branch = head.slice('# branch.head '.length)
  const revision = oid.slice('# branch.oid '.length, '# branch.oid '.length + 10)
  const label = unborn ? branch + ' · unborn' : (branch === '(detached)' ? 'Detached HEAD' : branch) + ' · ' + revision
  const history = unborn ? '' : run('log', '-100', '--no-show-signature', '--no-notes', '--no-decorate',
    '--no-patch', '--format=%h   %cs   %s   ·   %an', 'HEAD', '--')
  const status = changes.filter(line => !line.startsWith('# ')).map(line =>
    line.replace(/^1 (\S+) (?:\S+ ){6}/, '$1  ').replace(/^2 (\S+) (?:\S+ ){7}/, '$1  ')
      .replace(/^u (\S+) (?:\S+ ){8}/, '$1  ')).join('\n')
  return { root, label, history, status }
}

