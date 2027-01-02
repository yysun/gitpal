// Staging, committing and working tree diffs against real Git repositories.
import { fileURLToPath } from 'node:url'
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync, spawn } from 'node:child_process'
import { setTimeout as wait } from 'node:timers/promises'
import { realpathSync, mkdtempSync, mkdirSync, rmSync, writeFileSync, readFileSync, existsSync, unlinkSync, utimesSync, symlinkSync, renameSync, readdirSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { inspect, detail, findGit, initial, recoverable, watcherPath, write } from '../bin/repo.mjs'

const reader = fileURLToPath(new URL('../bin/reader.mjs', import.meta.url))
const odd = 'dir/a [1] é.txt'
const windows = process.platform === 'win32'
// MSYS reports parent 1 for a native Git process. Follow the actual hook
// ancestry on Windows and stop only the test commit or its reader.
function interrupt(helper) {
  if (!windows) return helper ? 'kill -9 $(ps -o ppid= -p $PPID)' : 'kill -9 $PPID'
  return `powershell.exe -NoProfile -NonInteractive -Command '
    function ParentOf($p) { Get-CimInstance Win32_Process -Filter "ProcessId = $($p.ParentProcessId)" }
    $shell = ParentOf (Get-CimInstance Win32_Process -Filter "ProcessId = $PID")
    if ($shell.Name -ne "sh.exe" -or $shell.CommandLine -notmatch "post-commit") { exit 1 }
    $target = ParentOf $shell
    if ($target.Name -eq "sh.exe" -and $target.CommandLine -match "post-commit") { $target = ParentOf $target }
    if ($target.Name -ne "git.exe" -or $target.CommandLine -notmatch "commit --quiet --cleanup=whitespace --file=-") { exit 1 }
    ${helper ? `$target = ParentOf $target
    if ($target.Name -ne "node.exe" -or $target.CommandLine -notmatch "reader[.]mjs.* --file ") { exit 1 }` : ''}
    Stop-Process -Id $target.ProcessId
  '`
}
const stopGit = interrupt(false)
const stopHelper = interrupt(true)

function fixture(t, { commit = true } = {}) {
  const base = realpathSync.native(mkdtempSync(join(tmpdir(), 'GitPal é 测试 ')))
  t.after(() => rmSync(base, { recursive: true, force: true, maxRetries: 4 }))
  const root = join(base, 'repo')
  const git = findGit()
  const run = (...args) => execFileSync(git, ['-C', root, ...args], { windowsHide: true, encoding: 'utf8', stdio: 'pipe' }).trim()
  const put = (path, body) => { mkdirSync(join(root, path, '..'), { recursive: true }); writeFileSync(join(root, path), body) }
  const hook = (name, body) => writeFileSync(join(root, '.git', 'hooks', name), '#!/bin/sh\n' + body + '\n', { mode: 0o755 })
  mkdirSync(root)
  run('init', '-q', '-b', 'main')
  for (const [key, value] of [['user.name', 'Tester'], ['user.email', 'test@example.org'], ['commit.gpgsign', 'false'],
    ['core.hooksPath', join(root, '.git', 'hooks')], ['core.autocrlf', 'false']]) run('config', key, value)
  if (commit) {
    put(odd, 'one\n')
    put('b.txt', 'one\n')
    run('add', '.')
    run('commit', '-qm', 'Initial')
  }
  const status = () => inspect(root, git, false).working.map(([path, code]) => code + ' ' + path).sort()
  const act = (action, ...paths) => write({ root, action, paths }, git)
  const shown = () => {
    const { label, head, working } = inspect(root, git, false)
    return { root, action: 'commit', label, head, staged: working.filter(([, code]) => !'.?'.includes(code[0])).map(([path, code]) => [path, code[0]]) }
  }
  const commitNow = (message, extra = {}, limit) => write({ ...shown(), message, ...extra }, git, limit)
  return { base, root, git, run, put, hook, status, act, shown, commitNow }
}

test('each half of a partly staged file has its own diff', t => {
  const { root, git, put, act, status } = fixture(t)
  const diff = side => detail({ root, action: 'diff', path: odd, side }, git).text
  put(odd, 'two\n')
  act('stage', odd)
  put(odd, 'three\n')
  assert.deepEqual(status(), ['MM ' + odd])
  assert.match(diff('staged'), /-one\n\+two/)
  assert.match(diff('unstaged'), /-two\n\+three/)
  act('stage', odd)
  assert.equal(diff('unstaged'), 'No unstaged changes')
  act('unstage', odd)
  assert.equal(diff('staged'), 'No staged changes')
  // The text of each half, and a file that Git does not know yet.
  const text = (side, path = odd) => detail({ root, action: 'file', path, side }, git).text
  act('stage', odd)
  put(odd, 'four\n')
  assert.deepEqual([text('staged'), text('unstaged')], ['three', 'four\n'])
  // A colon names an alternate data stream on Windows.
  const path = windows ? '-new [0]' : '0:new'
  put(path, 'x\n')
  assert.match(detail({ root, action: 'diff', path, side: 'unstaged' }, git).text, /^new file\n.*\n\+x$/)
  assert.equal(text('staged', path), 'This file is not in the index')
  act('stage', path)
  assert.equal(text('staged', path), 'x')
  assert.equal(detail({ root, action: 'diff', path, side: 'unstaged' }, git).text, 'No unstaged changes')
})

test('stage and unstage only the named files, also before the first commit', t => {
  const { root, put, act, status } = fixture(t, { commit: false })
  put(odd, 'x')
  put('dir/a 1 é.txt', 'matched if [1] were a pattern')
  act('stage', odd)
  assert.deepEqual(status(), ['?? dir/a 1 é.txt', 'A. ' + odd])
  act('unstage', odd)
  assert.deepEqual(status(), ['?? dir/a 1 é.txt', '?? ' + odd])
  put('b.txt', 'x')
  act('stage', odd, 'b.txt', 'vanished.txt')
  assert.deepEqual(status(), ['?? dir/a 1 é.txt', 'A. b.txt', 'A. ' + odd])
  unlinkSync(join(root, 'b.txt'))
  act('stage', 'b.txt')
  assert.deepEqual(status(), ['?? dir/a 1 é.txt', 'A. ' + odd])
})

test('deletions, ignored folders and files that became folders', t => {
  const { root, put, act, status, run } = fixture(t)
  put('.gitignore', '*.env\nbuild/\n')
  put('build/kept', 'one')
  run('add', '.gitignore')
  run('add', '-f', 'build/kept')
  run('commit', '-qm', 'Ignore')
  put('build/kept', 'two')
  unlinkSync(join(root, 'b.txt'))
  put('b.txt/secret.env', 'x')
  put('b.txt/new', 'x')
  act('stage', 'b.txt', 'build/kept')
  assert.deepEqual(status(), ['?? b.txt/new', 'D. b.txt', 'M. build/kept'])
  const target = join(root, '..', 'other')
  run('init', '-q', target)
  symlinkSync(target, join(root, 'link'), 'junction')
  if (windows) {
    assert.throws(() => act('stage', 'link'), /repository of its own/)
  } else {
    act('stage', 'link')
    assert.ok(status().includes('A. link'), 'a link to a repository is only a link')
  }
  put('was-file/unseen', 'x')
  act('stage', 'was-file')
  assert.ok(status().includes('?? was-file/unseen'), 'a listed new file that became a folder takes nothing in')
})

// What the window does around the three steps. The Trash is a folder here.
function discarding(t, options) {
  const f = fixture(t, options)
  const bin = join(f.base, 'bin')
  mkdirSync(bin)
  const step = (path, extra) => write({ root: f.root, action: 'discard', paths: [path], ...extra }, f.git)
  const trash = path => renameSync(join(f.root, path), join(bin, String(readdirSync(bin).length)))
  const thrown = () => readdirSync(bin).map(name => readFileSync(join(bin, name), 'utf8'))
  const discard = (path, between = () => {}) => {
    const { seen, question, title, yes } = step(path)
    assert.ok(question.includes(path) && title && yes)
    if (!step(path, { seen }).trash) return
    trash(path)
    between()
    return step(path, { seen, trashed: true })
  }
  return { ...f, step, trash, thrown, discard, text: path => readFileSync(join(f.root, path), 'utf8') }
}
const noBin = !recoverable(tmpdir()) && 'the drive has no Recycle Bin'

test('discard returns one file to its staged or committed version and keeps the edits', { skip: noBin }, t => {
  const { put, act, status, step, discard, thrown, text } = discarding(t)
  const beside = 'dir/a 1 é.txt'
  put(beside, 'matched if [1] were a pattern')
  put('b.txt', 'other')
  put(odd, 'edited')
  assert.match(step(odd).question, /last committed version/)
  assert.equal(text(odd), 'edited', 'asking changes nothing')
  discard(odd)
  assert.deepEqual([text(odd), thrown(), status()], ['one\n', ['edited'], ['.M b.txt', '?? ' + beside]])
  act('stage', 'b.txt')
  put('b.txt', 'later')
  assert.match(step('b.txt').question, /staged version/)
  discard('b.txt')
  assert.deepEqual([text('b.txt'), thrown(), status()], ['other', ['edited', 'later'], ['?? ' + beside, 'M. b.txt']])
  assert.throws(() => step('b.txt'), /no unstaged changes/)
  discard(beside)
  assert.deepEqual([thrown().at(-1), status()], ['matched if [1] were a pattern', ['M. b.txt']])
  for (const path of ['../b.txt', '.git/config', '/b.txt']) assert.throws(() => step(path), /Invalid file path/)
})

test('discard restores deleted files and drops files that were only announced', { skip: noBin }, t => {
  const { root, run, put, status, step, discard, trash, thrown, text } = discarding(t)
  rmSync(join(root, 'dir'), { recursive: true })
  assert.match(step(odd).title, /Restore/)
  discard(odd)
  assert.equal(text(odd), 'one\n', 'with its folder')
  // Git forgets that it was only announced once the file is gone, and would restore it empty.
  put('new.txt', 'new')
  run('add', '-N', 'new.txt')
  discard('new.txt')
  put('new.txt', 'new')
  run('add', '-N', 'new.txt')
  trash('new.txt')
  assert.match(step('new.txt').title, /Remove/)
  discard('new.txt')
  assert.ok(!existsSync(join(root, 'new.txt')))
  assert.deepEqual([status(), thrown()], [[], ['new', 'new']])
  // HEAD has this one too.
  run('rm', '--cached', '-q', 'b.txt')
  put('b.txt', 'mine')
  run('add', '-N', 'b.txt')
  discard('b.txt')
  assert.deepEqual([status(), existsSync(join(root, 'b.txt'))], [['D. b.txt'], false])
  put('b.txt', 'created again')
  discard('b.txt')
  assert.deepEqual([status(), thrown().at(-1)], [['D. b.txt'], 'created again'])
})

test('discard takes a link and not its target, and never goes through one', { skip: noBin || windows && 'links need rights' }, t => {
  const { base, root, put, status, step, discard } = discarding(t)
  put('target', 'keep')
  unlinkSync(join(root, 'b.txt'))
  symlinkSync('target', join(root, 'b.txt'))
  const { seen } = step('b.txt')
  assert.equal(step('b.txt', { seen }).trash, true)
  unlinkSync(join(root, 'b.txt'))
  step('b.txt', { seen, trashed: true })
  assert.deepEqual([readFileSync(join(root, 'b.txt'), 'utf8'), readFileSync(join(root, 'target'), 'utf8')], ['one\n', 'keep'])
  renameSync(join(root, 'dir'), join(base, 'outside'))
  symlinkSync(join(base, 'outside'), join(root, 'dir'))
  assert.throws(() => step(odd), /Nothing was discarded.*taken the place of a folder/)
  assert.ok(status().includes('?? dir'))
})

test('discard stops when the file or its staged version changed', { skip: noBin }, t => {
  const { base, root, run, put, act, status, step, discard, trash, thrown, text } = discarding(t)
  const stale = (path, change) => {
    const { seen } = step(path)
    change()
    assert.throws(() => step(path, { seen }), /Nothing was discarded/)
  }
  put('b.txt', 'mine')
  stale('b.txt', () => put('b.txt', 'them'))
  stale('b.txt', () => { run('update-index', '--chmod=+x', 'b.txt') })
  run('reset', '-q')
  stale('b.txt', () => act('stage', 'b.txt'))
  put('b.txt', 'again')
  assert.deepEqual(thrown(), [])
  // The Trash said yes but left the file.
  const { seen } = step('b.txt')
  const left = step('b.txt', { seen, trashed: true })
  assert.ok(left.kept && /did not take/.test(left.error) && text('b.txt') === 'again')
  // Another program is faster than the restore.
  assert.throws(() => discard('b.txt', () => put('b.txt', 'theirs')), /left that version alone/)
  assert.equal(text('b.txt'), 'theirs')
  const blob = run('rev-parse', ':b.txt')
  assert.throws(() => discard('b.txt', () => run('add', '-A')), new RegExp('Another program changed.*' + blob))
  assert.deepEqual([status().includes('D. b.txt'), existsSync(join(root, 'b.txt')), thrown()], [true, false, ['again', 'theirs']])
  // A locked index stops the restore, and a second try finishes it.
  put(odd, 'mine')
  const lock = join(root, '.git', 'index.lock')
  assert.throws(() => discard(odd, () => writeFileSync(lock, '')), error => /index\.lock/.test(error.message) && !/Nothing was/.test(error.message))
  unlinkSync(lock)
  discard(odd)
  assert.equal(text(odd), 'one\n')
  run('init', '-q', join(base, 'repo', 'nested'))
  put('nested/file', 'x')
  assert.throws(() => step('nested/file'), /no unstaged changes/)
})

test('discard needs a Recycle Bin on Windows', () => {
  assert.equal(recoverable('/', 'darwin'), true)
  // No drive of a Mac has one, so the Windows rule refuses there. A drive that does not exist has none either.
  assert.equal(recoverable(windows ? '\\\\.\\none\\repo' : '/', 'win32'), false)
})

test('discard refuses a conflict', t => {
  const { run, put, step } = discarding(t)
  run('switch', '-qc', 'side')
  put('b.txt', 'side\n')
  run('commit', '-qam', 'Side')
  run('switch', '-q', 'main')
  put('b.txt', 'main\n')
  run('commit', '-qam', 'Main')
  assert.throws(() => run('merge', 'side'))
  assert.throws(() => step('b.txt'), /merge conflict/)
})

test('discard applies filters, and the file leaves the list', { skip: noBin }, t => {
  const { run, put, status, discard, text, thrown, root } = discarding(t)
  put('.gitattributes', '*.up filter=up\n')
  run('config', 'filter.up.clean', 'tr a-z A-Z')
  run('config', 'filter.up.smudge', 'tr A-Z a-z')
  put('a.up', 'one\n')
  run('add', '.')
  run('commit', '-qm', 'Filtered')
  put('a.up', 'edited\n')
  const before = process.env.GIT_OPTIONAL_LOCKS
  process.env.GIT_OPTIONAL_LOCKS = '0'
  try { discard('a.up') } finally {
    if (before === undefined) delete process.env.GIT_OPTIONAL_LOCKS
    else process.env.GIT_OPTIONAL_LOCKS = before
  }
  assert.deepEqual([text('a.up'), status()], ['one\n', []])
  run('config', 'filter.up.smudge', 'false')
  run('config', 'filter.up.required', 'true')
  put('a.up', 'edited\n')
  assert.throws(() => discard('a.up'), /smudge/)
  assert.ok(!existsSync(join(root, 'a.up')) && thrown().length === 2)
  run('config', 'filter.up.smudge', 'tr A-Z a-z')
  discard('a.up')
  assert.equal(text('a.up'), 'one\n')
})

test('nested repositories are never staged', t => {
  const { root, put, act, status, run, commitNow } = fixture(t)
  run('worktree', 'add', '-q', '--detach', join(root, 'wt'))
  put('new', 'x')
  assert.throws(() => act('stage', 'wt/'), /repository of its own/)
  act('stage', 'new', 'wt/')
  assert.deepEqual(status(), ['?? wt/', 'A. new'])
  act('unstage', 'new')
  commitNow('All', { paths: ['new', 'wt/'] })
  assert.equal(run('show', '--name-only', '--format='), 'new')
  unlinkSync(join(root, 'b.txt'))
  run('init', '-q', join(root, 'b.txt'))
  assert.throws(() => act('stage', 'b.txt'), /repository of its own/)
  assert.equal(run('diff', '--cached', '--name-only', '--ignore-submodules=none'), '')
})

test('a request larger than a command line goes through the reader', t => {
  const { base, root, git, put, run } = fixture(t)
  // A deep Windows temp directory can push these fixture paths past MAX_PATH.
  if (windows) run('config', 'core.longpaths', 'true')
  const paths = Array.from({ length: 6000 }, (_, i) => 'many/' + 'long-name-'.repeat(18) + i)
  paths.forEach(path => put(path, ''))
  const file = join(base, 'request.json')
  writeFileSync(file, JSON.stringify({ root, git, action: 'stage', paths, path: paths[0], kind: 'diff', side: 'staged' }))
  assert.ok(readFileSync(file).length > 1 << 20)
  const answer = JSON.parse(Buffer.from(execFileSync(process.execPath, [reader, '--file', file],
    { encoding: 'utf8', maxBuffer: 1 << 28 }), 'base64').toString())
  assert.equal(answer.error, undefined)
  assert.equal(answer.fresh.working.filter(([, code]) => code === 'A.').length, 6000)
  assert.match(answer.fresh.preview, /new file/)
})

test('reading runs no filter or hook and keeps the index, staging applies the filter', async t => {
  const { root, git, run, put, act, hook } = fixture(t)
  put('.gitattributes', '*.big filter=mark\n')
  run('config', 'filter.mark.clean', "sh -c 'touch ran; sed s/body/pointer/'")
  put('a.big', 'body\n')
  for (const name of ['pre-commit', 'post-index-change', 'reference-transaction']) hook(name, 'touch ran')
  // An untouched file with a new date tempts Git to refresh the index.
  utimesSync(join(root, 'b.txt'), new Date(), new Date(Date.now() - 60000))
  const before = readFileSync(join(root, '.git', 'index'))
  inspect(root, git)
  detail({ root, action: 'diff', path: 'b.txt', side: 'unstaged' }, git)
  detail({ root, action: 'diff', path: 'b.txt', side: 'staged' }, git)
  assert.equal(existsSync(join(root, 'ran')), false)
  assert.deepEqual(readFileSync(join(root, '.git', 'index')), before)
  act('stage', 'a.big')
  assert.equal(run('show', ':a.big'), 'pointer')
  assert.equal(existsSync(join(root, 'ran')), true)
})

test('hooks decide as in a terminal', t => {
  const { root, run, put, act, hook, commitNow } = fixture(t)
  const head = run('rev-parse', 'HEAD')
  put('bad.js', 'x')
  act('stage', 'bad.js')
  hook('pre-commit', 'test -z "$npm_config_probe$GIT_CONFIG_PARAMETERS" || exit 9\n' +
    'for f in $(git diff --cached --name-only -- "*.js"); do echo "refused $f"; exit 1; done')
  process.env.npm_config_probe = 'x'
  t.after(() => { delete process.env.npm_config_probe })
  assert.throws(() => commitNow('Bad'), /refused bad\.js/)
  assert.equal(run('rev-parse', 'HEAD'), head)
  hook('pre-commit', 'echo run >> .git/runs; echo "Unable to create .git/index.lock\': File exists"; exit 1'.replace("\\'", "'"))
  assert.throws(() => commitNow('Bad'), /File exists/)
  assert.equal(readFileSync(join(root, '.git', 'runs'), 'utf8'), 'run\n', 'a hook runs once')
  hook('pre-commit', 'exit 0')
  assert.deepEqual(commitNow('Good'), {})
  assert.equal(run('log', '-1', '--format=%s %an'), 'Good Tester')
})

test('a hook may leave a process running or outlast the limit', t => {
  const { run, put, act, hook, commitNow } = fixture(t)
  put('b.txt', '2')
  act('stage', 'b.txt')
  hook('post-commit', 'sleep 5 &')
  const start = Date.now()
  assert.deepEqual(commitNow('Two'), {})
  assert.ok(Date.now() - start < 4000, 'waits for Git only')
  put('b.txt', '3')
  act('stage', 'b.txt')
  hook('post-commit', 'exec sleep 5')
  hook('commit-msg', 'echo Change-Id >> "$1"')
  assert.throws(() => commitNow('Three', {}, 1500), /Check the repository.*in time.*HEAD moved/s)
  assert.match(run('log', '-1', '--format=%B'), /Three\s+Change-Id/)
  put('b.txt', '4')
  act('stage', 'b.txt')
  hook('pre-commit', 'exec sleep 5')
  assert.throws(() => commitNow('Four', {}, 1000), /No commit was recorded/)
})

test('the message is kept as typed, also for a first commit', t => {
  const { run, put, act, commitNow } = fixture(t, { commit: false })
  run('config', 'commit.cleanup', 'strip')
  put('a', 'x')
  act('stage', 'a')
  assert.throws(() => commitNow(' \n'), /Enter a commit message/)
  assert.deepEqual(commitNow('Ünïcode 测试\n\n# kept\nlast'), {})
  assert.equal(run('log', '-1', '--format=%B'), 'Ünïcode 测试\n\n# kept\nlast')
})

test('commit refuses anything the window did not show', t => {
  const { base, root, git, run, put, act, shown, status } = fixture(t)
  const message = 'No'
  const refuse = (request, reason) => {
    const head = run('rev-parse', 'HEAD')
    const before = status()
    assert.throws(() => write({ ...request, message }, git), reason)
    assert.equal(run('rev-parse', 'HEAD'), head)
    assert.deepEqual(status(), before)
  }
  put('b.txt', '2')
  put('c', 'x')
  act('stage', 'b.txt')
  let request = shown()
  act('stage', 'c')
  refuse(request, /Nothing was committed[^]*A c/)
  act('unstage', 'c', 'b.txt')
  request = { ...shown(), paths: ['b.txt'] }
  run('switch', '-qc', 'other')
  refuse(request, /You saw main · .*now at other · /s)
  request = { ...shown(), paths: ['b.txt'] }
  run('commit', '-q', '--allow-empty', '-m', 'Agent')
  refuse(request, /now at other/)
  run('init', '-q', join(base, 'sub'))
  run('-C', join(base, 'sub'), '-c', 'user.name=T', '-c', 'user.email=t@example.org', 'commit', '-q', '--allow-empty', '-m', 'x')
  run('-c', 'protocol.file.allow=always', 'submodule', '--quiet', 'add', join(base, 'sub'), 'sub')
  run('reset', '-q', '.gitmodules')
  refuse({ ...shown(), paths: ['b.txt'] }, /A sub[^]*Submodules are not listed/)
})

test('changes during a hook are reported', async t => {
  const { root, git, run, put, act, shown, hook } = fixture(t)
  put('b.txt', '2')
  put('extra', 'x')
  act('stage', 'b.txt')
  hook('pre-commit', 'git add extra')
  assert.match(write({ ...shown(), message: 'Two' }, git).notice, /not in the list:\nextra$/)
  put('b.txt', '3')
  act('stage', 'b.txt')
  hook('pre-commit', 'touch "$(git rev-parse --git-dir)/started"; sleep 2')
  const request = { ...shown(), message: 'Three', git }
  const child = spawn(process.execPath, [reader, Buffer.from(JSON.stringify(request)).toString('base64')], { stdio: ['ignore', 'pipe', 'inherit'] })
  let out = ''
  child.stdout.on('data', chunk => { out += chunk })
  while (!existsSync(join(root, '.git', 'started'))) await wait(20)
  run('symbolic-ref', 'HEAD', 'refs/heads/elsewhere')
  run('branch', 'elsewhere', 'main')
  await new Promise(resolve => child.on('close', resolve))
  const answer = JSON.parse(Buffer.from(out, 'base64'))
  assert.match(answer.notice, /branch changed[^]*elsewhere/)
  assert.equal(run('log', '-1', '--format=%s', 'elsewhere'), 'Three')
})

test('a recorded commit is never reported as failed', t => {
  const { root, run, put, act, hook, commitNow } = fixture(t)
  put('b.txt', '2')
  act('stage', 'b.txt')
  hook('post-commit', 'mv .git/config .git/saved; echo "[broken" > .git/config')
  assert.match(commitNow('Done').notice, /was recorded, but GitPal could not check it/)
  renameSync(join(root, '.git', 'saved'), join(root, '.git', 'config'))
  assert.equal(run('log', '-1', '--format=%s'), 'Done')
  const unsure = /^Check the repository before you retry.*HEAD moved/
  put('b.txt', '3')
  act('stage', 'b.txt')
  hook('post-commit', stopGit)
  assert.throws(() => commitNow('Killed'), { message: unsure })
  assert.equal(run('log', '-1', '--format=%s'), 'Killed')
  put('b.txt', '4')
  act('stage', 'b.txt')
  hook('post-commit', 'rm .git/hooks/post-commit; git commit -q --allow-empty -m Agent; ' + stopGit)
  assert.throws(() => commitNow('Mine'), { message: unsure })
  assert.equal(run('log', '-2', '--format=%s'), 'Agent\nMine')
  run('branch', 'old')
  put('b.txt', '5')
  act('stage', 'b.txt')
  hook('post-commit', 'git symbolic-ref HEAD refs/heads/old; ' + stopGit)
  assert.throws(() => commitNow('Left behind'), /could not find out/)
  assert.equal(run('log', '-1', '--format=%s', 'main'), 'Left behind')
})

test('a first commit that fails says so, unless nobody can tell', t => {
  const { put, act, hook, commitNow } = fixture(t, { commit: false })
  put('a', 'x')
  act('stage', 'a')
  hook('pre-commit', 'echo refused; exit 1')
  assert.throws(() => commitNow('One'), { message: 'refused' })
  hook('pre-commit', 'exec sleep 5')
  assert.throws(() => commitNow('One', {}, 1000), /No commit was recorded/)
  hook('pre-commit', 'exit 0')
  hook('post-commit', 'echo broken > .git/HEAD; ' + stopGit)
  assert.throws(() => commitNow('One'), /could not find out/)
})

test('merges: markers, prepared message, two parents', t => {
  const { root, git, run, put, act, status, commitNow } = fixture(t)
  run('switch', '-qc', 'side')
  put('b.txt', 'side\n')
  put('side.txt', 'x')
  run('add', '.')
  run('commit', '-qm', 'Side')
  run('switch', '-q', 'main')
  put('b.txt', 'main\n')
  run('commit', '-qam', 'Main')
  const merge = () => assert.throws(() => run('merge', 'side'))
  const now = () => inspect(root, git, false)
  merge()
  assert.deepEqual([now().operation, now().message], ['merge', "Merge branch 'side'"])
  assert.deepEqual(status(), ['A. side.txt', 'UU b.txt'])
  assert.match(act('stage', 'b.txt').question, /stage b\.txt with merge conflicts/)
  assert.deepEqual(status(), ['A. side.txt', 'UU b.txt'])
  put('b.txt', 'both\n')
  assert.deepEqual(act('stage', 'b.txt'), {})
  assert.deepEqual(commitNow('Merged'), {}, 'no notice for an ordinary merge')
  assert.equal(run('log', '-1', '--format=%P').split(' ').length, 2)
  assert.deepEqual([now().operation, now().message], ['', ''])
  run('reset', '-q', '--hard', 'HEAD^')
  merge()
  run('checkout', '-q', '--ours', 'b.txt')
  run('rm', '-qf', 'side.txt')
  put('unrelated', 'x')
  act('stage', 'b.txt')
  assert.deepEqual(status(), ['?? unrelated'])
  assert.deepEqual(commitNow('Ours'), {})
  assert.equal(run('log', '-1', '--format=%P').split(' ').length, 2)
  assert.deepEqual(status(), ['?? unrelated'])
  put('b.txt', '<<<<<<< x\n')
  assert.deepEqual(act('stage', 'b.txt'), {}, 'markers matter only in a conflict')
})

test('cherry-pick and rebase in progress', t => {
  const { root, git, run, put, act, commitNow } = fixture(t)
  run('switch', '-qc', 'side')
  put('b.txt', 'side\n')
  run('commit', '-qam', 'Side')
  run('switch', '-q', 'main')
  put('b.txt', 'main\n')
  run('commit', '-qam', 'Main')
  assert.throws(() => run('cherry-pick', 'side'))
  let now = inspect(root, git, false)
  assert.deepEqual([now.operation, now.message], ['pick', 'Side'])
  run('cherry-pick', '--abort')
  assert.throws(() => run('rebase', 'side'))
  now = inspect(root, git, false)
  assert.deepEqual([now.operation, now.message], ['rebase', ''])
  put('b.txt', 'both\n')
  act('stage', 'b.txt')
  const head = run('rev-parse', 'HEAD')
  assert.throws(() => commitNow('No'), /Finish the rebase/)
  assert.equal(run('rev-parse', 'HEAD'), head)
})

test('a locked index is waited for, then reported', async t => {
  const { root, put, act, status } = fixture(t)
  const lock = join(root, '.git', 'index.lock')
  put('b.txt', '2')
  writeFileSync(lock, '')
  const child = spawn(process.execPath, ['-e', 'setTimeout(() => require("fs").unlinkSync(process.argv[1]), 500)', lock])
  act('stage', 'b.txt')
  assert.deepEqual(status(), ['M. b.txt'])
  if (child.exitCode === null) await new Promise(resolve => child.on('close', resolve))
  writeFileSync(lock, '')
  assert.throws(() => act('unstage', 'b.txt'), /index\.lock/)
  assert.deepEqual(status(), ['M. b.txt'])
})

test('a commit checks the list after another program finishes staging', async t => {
  const { root, git, run, put, act, shown, commitNow } = fixture(t)
  const head = run('rev-parse', 'HEAD')
  put('b.txt', '2')
  act('stage', 'b.txt')
  const seen = shown()
  put('.gitattributes', 'agent filter=slow\n')
  put('agent', 'x')
  run('config', 'filter.slow.clean', "sh -c 'sleep 0.6; cat'")
  const child = spawn(git, ['-C', root, 'add', 'agent'])
  const done = new Promise(resolve => child.on('close', resolve))
  while (!existsSync(join(root, '.git', 'index.lock'))) await wait(5)
  assert.throws(() => commitNow('Mine', seen), /differs from the list you saw:\nA agent/)
  await done
  assert.equal(run('rev-parse', 'HEAD'), head)
})

if (process.env.GITPAL_TEST_ENGINE) test('Godot Commit', { concurrency: true }, async t => {
  await Promise.all(['view', 'stage', 'commit', 'merge', 'slow', 'many', 'overtaken', 'quick', 'failing', 'discard', 'close'].map(name => t.test(name, async t => {
    const { base, root, git, run, put } = fixture(t, { commit: false })
    for (const path of ['b.txt', 'gone.txt']) put(path, '1\n')
    run('add', '.')
    run('commit', '-qm', 'Initial')
    const other = join(base, 'other')
    run('init', '-q', '-b', 'main', other)
    for (const pair of [['user.name', 'T'], ['user.email', 't@example.org'], ['commit.gpgsign', 'false']]) run('-C', other, 'config', ...pair)
    writeFileSync(join(other, 'new.txt'), 'new')
    const config = join(base, 'launch.json')
    const snapshot = { ...initial(base, git), git, watcher: watcherPath(), version: 'test', node: process.execPath, helper: reader }
    writeFileSync(config, JSON.stringify({ snapshot, a: root, b: other, stopGit, stopHelper }))
    const child = spawn(process.env.GITPAL_TEST_ENGINE, ['--headless', '--path', 'app', '--script', '../test/source.gd', '--', config, name],
      { windowsHide: true, timeout: 90000 })
    let output = ''
    for (const stream of [child.stdout, child.stderr]) stream.on('data', chunk => { output += chunk })
    await new Promise(resolve => child.on('close', resolve))
    assert.match(output, new RegExp('PASS ' + name), output)
    assert.doesNotMatch(output, /SCRIPT ERROR/, output)
    for (const line of output.match(/^20,000.*/gm) ?? []) t.diagnostic(line)
  })))
})
