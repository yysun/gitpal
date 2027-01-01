// Real Git and filesystem boundaries for the workspace reader.
import { fileURLToPath, pathToFileURL } from 'node:url'
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFile, execFileSync, spawn } from 'node:child_process'
import { promisify } from 'node:util'
import { once } from 'node:events'
import { setTimeout as wait } from 'node:timers/promises'
import { realpathSync, mkdtempSync, mkdirSync, rmSync, writeFileSync, symlinkSync, existsSync, readFileSync, statSync, utimesSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { discover, initial, inspect, detail, findGit, watcherPath, write } from '../bin/repo.mjs'

function fixture(t) {
  const base = realpathSync.native(mkdtempSync(join(tmpdir(), 'GitPal é 测试 ')))
  t.after(() => rmSync(base, { recursive: true, force: true, maxRetries: 4 }))
  const root = join(base, 'A')
  const other = join(base, 'B')
  const git = findGit()
  const run = (...args) => execFileSync(git, ['-C', root, ...args], { windowsHide: true })
  mkdirSync(root)
  run('init', '-b', 'main')
  run('init', '-b', 'other', other)
  writeFileSync(join(other, 'new.txt'), 'new')
  const path = 'a [1] é.txt'
  writeFileSync(join(root, path), 'original\n')
  run('add', '.')
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'commit', '-m', 'Initial')
  writeFileSync(join(root, path), 'modified')
  return { base, root, other, path, git, run }
}

test('branch switch protects edits and rejects stale choices', t => {
  const { root, git, run, path } = fixture(t)
  run('branch', 'topic')
  const { head, label } = inspect(root, git)
  const request = { root, action: 'switch', branch: 'topic', head, label }
  write(request, git)
  assert.equal(run('branch', '--show-current').toString().trim(), 'topic')
  assert.throws(() => write(request, git), /HEAD changed/)
  run('add', '.')
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'commit', '-m', 'Change')
  writeFileSync(join(root, path), 'keep me')
  const next = inspect(root, git)
  assert.throws(() => write({ ...request, branch: 'main', head: next.head, label: next.label }, git))
  assert.equal(readFileSync(join(root, path), 'utf8'), 'keep me')
  assert.equal(run('branch', '--show-current').toString().trim(), 'topic')
})

test('literal paths, root changes, guarded previews and external diff isolation', t => {
  const { root, other, git, path, run } = fixture(t)
  run('config', 'diff.external', 'touch sentinel')
  const snapshot = inspect(root)
  const read = (action, name = path) => detail({ root, action, path: name, oid: action === 'file' ? '' : snapshot.commits[0].oid }, git)
  assert.deepEqual(snapshot.working, [[path, '.M']])
  assert.deepEqual(read('changes').changes, [[path, 'A']])
  assert.match(read('diff').text, /\+original/)
  assert.equal(existsSync(join(root, 'sentinel')), false)
  assert.equal(read('file').text, 'modified')
  assert.throws(() => read('file', '../B/new.txt'))
  assert.throws(() => read('file', 'missing'))
  symlinkSync(other, join(root, 'link'), 'junction')
  assert.match(read('file', 'link/new.txt').text, /disabled/)
  assert.throws(() => detail({ root: join(root, 'link'), action: 'file', path: 'new.txt' }, git), /location changed/)
  writeFileSync(join(root, path), Buffer.alloc(8))
  assert.match(read('file').text, /Binary/)
  assert.throws(() => detail({ root, action: 'changes', oid: '--help' }, git))
})

test('text at a commit and diffs of the working tree', t => {
  const { root, other, git, path, run } = fixture(t)
  run('config', 'diff.external', 'touch sentinel')
  // Nothing the repository configures may run.
  for (const key of ['filter.x.clean', 'filter.x.smudge', 'diff.x.textconv']) run('config', key, 'touch sentinel')
  const save = message => run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'commit', '-m', message)
  const first = inspect(root).commits[0].oid
  const text = (name, oid) => detail({ root, action: 'file', path: name, oid }, git).text
  const diff = (name = path) => detail({ root, action: 'diff', path: name, oid: '' }, git).text
  assert.equal(text(path, first), 'original')
  assert.equal(text('absent', first), 'This commit has no such file')
  // Staged and unstaged edits show together.
  writeFileSync(join(root, path), 'original\nstaged\n')
  run('add', '.')
  writeFileSync(join(root, path), 'original\nstaged\nlater\n')
  assert.match(diff(), /\+staged\n\+later/)
  assert.equal(existsSync(join(root, 'sentinel')), false)
  // New files, tracked or not, are all additions.
  for (const name of ['-new', 'added']) writeFileSync(join(root, name), 'one\ntwo\n')
  run('add', 'added')
  for (const name of ['-new', 'added']) assert.equal(diff(name), 'new file\n@@ -0,0 +1,2 @@\n+one\n+two')
  writeFileSync(join(root, 'raw'), Buffer.alloc(8))
  assert.match(diff('raw'), /^Binary/)
  assert.throws(() => diff('../B/new.txt'))
  writeFileSync(join(root, 'big'), 'x'.repeat(600 * 1024))
  assert.match(diff('big'), /limit/)
  run('add', '.')
  save('Second')
  const second = inspect(root).commits[0].oid
  // Reading never writes the index, even when only a file's time has changed.
  const index = join(root, '.git', 'index')
  utimesSync(join(root, path), 1, 1)
  const before = [readFileSync(index), statSync(index).mtimeMs]
  assert.equal(diff(), 'No changes')
  assert.deepEqual([readFileSync(index), statSync(index).mtimeMs], before)
  writeFileSync(join(root, '.git', 'info', 'attributes'), '* filter=x diff=x\n')
  writeFileSync(join(root, path), 'filtered\n')
  assert.match(diff(), /\+filtered/)
  assert.match(text(path, second), /later/)
  assert.equal(existsSync(join(root, 'sentinel')), false)
  assert.match(text('raw', second), /^Binary/)
  assert.match(text('big', second), /limit/)
  rmSync(join(root, path))
  assert.match(diff(), /-original/)
  assert.match(text(path, second), /later/)
  // Before the first commit everything is new.
  assert.equal(detail({ root: other, action: 'diff', path: 'new.txt' }, git).text, 'new file\n@@ -0,0 +1,1 @@\n+new')
})

test('branch counts compare HEAD with the configured upstream', t => {
  const { root, git, run } = fixture(t)
  const counts = () => inspect(root, git).tracking
  assert.equal(counts(), null)
  run('remote', 'add', 'origin', '.')
  const upstream = 'refs/remotes/origin/topic'
  run('update-ref', upstream, 'HEAD')
  run('branch', '--set-upstream-to=origin/topic', 'main')
  assert.deepEqual(counts(), { behind: 0, ahead: 0 })
  const commit = message => run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org',
    '-c', 'commit.gpgsign=false', 'commit', '--allow-empty', '-m', message)
  commit('local')
  assert.deepEqual(counts(), { behind: 0, ahead: 1 })
  assert.equal(inspect(root, git).reminders[0].action, 'Push')
  run('switch', '-c', 'other', 'HEAD~1')
  commit('remote one')
  commit('remote two')
  run('update-ref', upstream, 'HEAD')
  run('switch', 'main')
  assert.deepEqual(counts(), { behind: 2, ahead: 1 })
  assert.equal(inspect(root, git).reminders[0].action, 'Sync…')
  run('update-ref', '-d', upstream)
  assert.equal(counts(), null)
  assert.match(inspect(root, git).reminders[0].title, /Missing upstream/)
})

test('reminders distinguish linked worktrees, staged changes and detached HEAD', t => {
  const { root, base, git, run } = fixture(t)
  const items = () => inspect(root, git).reminders
  assert.deepEqual(items(), [])
  run('worktree', 'add', '-b', 'topic', join(base, 'linked'))
  run('branch', 'done')
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false',
    'commit', '--allow-empty', '-m', 'Advance main')
  run('add', '.')
  const list = items()
  assert.deepEqual(list.map(item => item.kind), ['mergedTree'])
  assert.equal(list.find(item => item.action === 'Remove').path.split('/').at(-1), 'linked')
  run('remote', 'add', 'origin', '.')
  run('update-ref', 'refs/remotes/origin/main', 'HEAD~1')
  run('branch', '--set-upstream-to=origin/main', 'main')
  assert.deepEqual(items().map(item => item.kind), ['mergedTree', 'push'])
  run('switch', '--detach')
  assert.equal(items()[0].kind, 'detached')
})

test('removing a merged worktree checks changes, locks and the confirmed tip before deleting both', t => {
  const { root, base, git, run, path } = fixture(t)
  const linked = join(base, 'linked folder')
  run('worktree', 'add', '-b', 'topic', linked)
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false',
    'commit', '--allow-empty', '-m', 'Advance main')
  const cleanup = inspect(root, git).reminders[0]
  const remove = (item = cleanup) => write({ root, action: 'remove', cleanup: item }, git)
  assert.throws(() => remove({ ...cleanup, head: 'stale' }), /changed/)
  run('worktree', 'lock', linked)
  assert.throws(() => remove(), /changed/)
  run('worktree', 'unlock', linked)
  writeFileSync(join(linked, path), 'keep me')
  assert.throws(() => remove(), /Nothing was removed/)
  assert.equal(readFileSync(join(linked, path), 'utf8'), 'keep me')
  run('-C', linked, 'restore', '--', path)
  writeFileSync(join(linked, 'extra'), 'untracked')
  assert.throws(() => remove(), /Nothing was removed/)
  rmSync(join(linked, 'extra'))
  writeFileSync(join(root, '.git', 'info', 'exclude'), 'cache/\n')
  mkdirSync(join(linked, 'cache'))
  writeFileSync(join(linked, 'cache', 'file'), 'ignored')
  const warning = remove()
  assert.match(warning.question, /cache\//)
  assert.ok(existsSync(join(linked, 'cache', 'file')))
  remove({ ...cleanup, ignored: warning.ignored })
  assert.equal(existsSync(linked), false)
  assert.ok(!inspect(root, git).branches.includes('topic'))
  assert.equal(readFileSync(join(root, path), 'utf8'), 'modified')
})

test('history relates local branches and always includes HEAD', t => {
  const { root, git, run } = fixture(t)
  const tree = String(run('write-tree')).trim()
  const commit = (subject, seconds, ...parents) => String(execFileSync(git, ['-C', root, 'commit-tree', tree, '-m', subject,
    ...parents.flatMap(p => ['-p', p])], { windowsHide: true, env: { ...process.env,
    GIT_AUTHOR_NAME: 'T', GIT_AUTHOR_EMAIL: 't@example.org', GIT_COMMITTER_NAME: 'T', GIT_COMMITTER_EMAIL: 't@example.org',
    GIT_AUTHOR_DATE: seconds + ' +0000', GIT_COMMITTER_DATE: seconds + ' +0000' } })).trim()
  const read = () => {
    const snapshot = inspect(root, git)
    const ids = snapshot.commits.map(c => c.oid)
    assert.equal(new Set(ids).size, ids.length, 'no duplicates')
    snapshot.commits.forEach((c, i) => c.parents.forEach(p => assert.ok(!ids.includes(p) || ids.indexOf(p) > i, 'child first')))
    return { ...snapshot, ids, at: oid => snapshot.commits[ids.indexOf(oid)] }
  }
  const base = commit('base', 1700000000)
  const side = commit('side', 1700000100, base)
  const merge = commit('merge', 1700000200, base, side)
  const tied = commit('same second', 1700000200, merge)
  const early = commit('clock behind', 1600000000, tied)
  run('update-ref', 'refs/heads/main', merge)
  run('update-ref', 'refs/heads/work', tied)
  run('update-ref', 'refs/heads/z/early', early)
  run('update-ref', 'refs/remotes/origin/main', side)
  run('update-ref', 'refs/remotes/origin/HEAD', side)
  run('update-ref', 'refs/tags/v1', base)
  let view = read()
  assert.deepEqual(view.ids, [early, tied, merge, side, base])
  assert.deepEqual(view.at(merge).parents, [base, side])
  assert.equal(view.head, merge)
  assert.match(view.label, new RegExp('^main · ' + merge.slice(0, 10)))
  assert.deepEqual(view.at(merge).refs, [{ name: 'main', kind: 'branch' }])
  assert.deepEqual(view.at(side).refs, [{ name: 'origin/main', kind: 'remote' }])
  assert.deepEqual(view.at(base).refs, [{ name: 'v1', kind: 'tag' }])

  let tip = early
  for (let i = 0; i < 205; i++) tip = commit('busy ' + i, 1700001000 + i, tip)
  run('update-ref', 'refs/heads/busy', tip)
  run('update-ref', '--no-deref', 'HEAD', side)
  view = read()
  assert.equal(view.ids[0], tip)
  assert.equal(view.head, side)
  assert.ok(view.at(side) && view.at(base))
  assert.match(view.label, new RegExp('^Detached HEAD · ' + side.slice(0, 10)))
  run('symbolic-ref', 'HEAD', 'refs/heads/new')
  view = read()
  assert.equal(view.head, '')
  assert.equal(view.ids[0], tip, 'an orphan checkout keeps the other branches')
})

test('history labels other worktrees and lists detached ones', t => {
  const { base, root, git, run } = fixture(t)
  const initialCommit = String(run('rev-parse', 'HEAD')).trim()
  const user = ['-c', 'user.name=T', '-c', 'user.email=t@example.org', '-c', 'commit.gpgsign=false']
  const [feature, one, two, gone] = ['feature é', '1/A', '2/A', 'gone'].map(name => join(base, name))
  run('worktree', 'add', '-q', '-b', 'feature', feature)
  for (const dir of [one, two, gone]) run('worktree', 'add', '-q', '--detach', dir)
  execFileSync(git, ['-C', one, ...user, 'commit', '-q', '--allow-empty', '-m', 'Detached work'], { windowsHide: true })
  rmSync(gone, { recursive: true })
  const names = (dir, subject) => inspect(dir, git).commits.find(c => c.subject === subject).refs
    .filter(ref => ref.kind === 'worktree').map(ref => ref.name).sort()
  assert.deepEqual(names(root, 'Detached work'), ['1/A'])
  assert.deepEqual(names(root, 'Initial'), ['2/A', 'feature é'])
  assert.deepEqual(names(feature, 'Initial'), ['2/A', root.split(/[\\/]/).slice(-2).join('/')].sort())
  assert.equal(inspect(one, git).commits.find(c => c.subject === 'Detached work').refs.length, 0, 'the open worktree is HEAD')
  const { head, trees } = inspect(root, git)
  assert.equal(head, initialCommit)
  const main = root.split(/[\\/]/).slice(-2).join('/')
  const listed = trees => trees.map(tree => [tree.name, tree.detached, tree.current])
  assert.deepEqual(listed(trees)[0], [main, false, true])
  assert.deepEqual(trees.map(tree => [tree.name, tree.branch]).sort(), [['1/A', ''], ['2/A', ''], [main, 'main'], ['feature é', 'feature']].sort())
  assert.deepEqual(listed(trees).sort(), [['1/A', true, false], ['2/A', true, false], [main, false, true], ['feature é', false, false]].sort())
  assert.deepEqual(inspect(one, git).trees.map(tree => tree.name), trees.map(tree => tree.name), 'the order does not depend on the open one')
  assert.deepEqual(inspect(one, git).trees.filter(tree => tree.current).map(tree => tree.name), ['1/A'])
})

test('empty repositories and shallow clones', t => {
  const { base, root, other, git, run } = fixture(t)
  assert.deepEqual([inspect(other, git).head, inspect(other, git).commits], ['', []])
  run('-c', 'user.name=T', '-c', 'user.email=t@example.org', '-c', 'commit.gpgsign=false', 'commit', '-qam', 'Second')
  const clone = join(base, 'shallow')
  run('clone', '-q', '--depth', '1', pathToFileURL(root).href, clone)
  const { commits } = inspect(clone, git)
  assert.equal(commits.length, 1)
  assert.deepEqual(commits[0].parents, ['shallow'])
  assert.deepEqual(inspect(root, git).commits.at(-1).parents, [])
})

test('outside Git starts a chooser without creating metadata', t => {
  const { base, git } = fixture(t)
  assert.equal(initial(base, git).chooser, true)
  assert.equal(existsSync(join(base, '.git')), false)
  assert.throws(() => initial(join(base, 'absent'), git))
})

test('bounded discovery includes linked trees and skips links and dependencies', t => {
  const { base, root, other, run } = fixture(t)
  const linked = join(base, 'linked')
  run('worktree', 'add', '-q', '--detach', linked)
  mkdirSync(join(base, 'node_modules', 'fake', '.git'), { recursive: true })
  symlinkSync(other, join(root, 'alias'), 'junction')
  assert.deepEqual(discover(base).roots.sort(), [root, other, linked].sort())
  assert.equal(discover(base, 1).partial, true)
})

test('linked worktree watcher signals metadata changes and exits on pipe close', { timeout: 10000 }, async t => {
  const { base, git, run } = fixture(t)
  const root = join(base, 'linked')
  run('worktree', 'add', '-q', '--detach', root)
  const child = spawn(watcherPath(), inspect(root, git).watchDirs, { windowsHide: true })
  t.after(() => child.stdin.end())
  const done = once(child, 'exit')
  assert.equal(String((await once(child.stdout, 'data'))[0]), '!')
  const changed = once(child.stdout, 'data')
  run('branch', 'another')
  assert.equal(String((await changed)[0]), '!')
  let signals = ''
  child.stdout.on('data', chunk => { signals += chunk })
  for (let i = 0; i < 12; i++) {
    for (let j = 0; j < 25; j++) writeFileSync(join(root, 'build-output'), String(i + j))
    await wait(100)
  }
  assert.equal(signals, '', 'no scans during a burst')
  await wait(1200)
  assert.equal(signals, '!', 'one trailing scan for 300 writes')
  child.stdin.end()
  assert.equal((await done)[0], 0)
})

if (process.env.GITPAL_TEST_ENGINE) test('Godot lane layout', () => {
  assert.match(execFileSync(process.env.GITPAL_TEST_ENGINE, ['--headless', '--path', 'app', '--script', '../test/lanes.gd'],
    { encoding: 'utf8', timeout: 30000, windowsHide: true }), /PASS lanes/)
})

// These mostly wait for file notifications, so they run side by side on their own repositories.
if (process.env.GITPAL_TEST_ENGINE) test('Godot live repositories', { concurrency: true }, async t => {
  const live = part => t.test(part, async t => {
    const { base, root, other, path, git } = fixture(t)
    if (part === 'previews') {
      mkdirSync(join(root, 'docs'))
      // Leave room to scroll past the screenshot even when the quick start is short.
      const readme = readFileSync(new URL('../README.md', import.meta.url), 'utf8')
      writeFileSync(join(root, 'README.md'), readme + '\n\nMore text for scrolling.'.repeat(30))
      writeFileSync(join(root, 'docs/gitpal.png'), readFileSync(new URL('../docs/gitpal.png', import.meta.url)))
    }
    const config = join(base, 'launch.json')
    const snapshot = { ...initial(base, git), git, watcher: watcherPath(), version: 'test', node: process.execPath,
      helper: fileURLToPath(new URL('../bin/reader.mjs', import.meta.url)) }
    writeFileSync(config, JSON.stringify({ snapshot, a: root, b: other, base, path }))
    const { stdout } = await promisify(execFile)(process.env.GITPAL_TEST_ENGINE,
      ['--headless', '--log-file', join(base, 'godot.log'), '--path', 'app', '--script', '../test/live.gd', '--', config, part],
      { encoding: 'utf8', timeout: 60000, windowsHide: true,
        env: { ...process.env, CLAUDE_CONFIG_DIR: join(base, 'claude') } })
    assert.match(stdout, /PASS live repositories/)
  })
  await Promise.all(['refresh', 'steps', 'previews', 'fetch', 'remote', 'shortcuts'].map(live))
})
