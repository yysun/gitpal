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
  const commit = (at, message) => run('-C', at, '-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'commit', '--allow-empty', '-m', message)
  const linked = join(base, 'linked')
  run('worktree', 'add', '-b', 'topic', linked)
  run('branch', 'done')
  commit(root, 'Advance main')
  assert.deepEqual(items(), [], 'a worktree without commits is new, not finished')
  commit(linked, 'Work')
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'merge', '--no-ff', '-m', 'Merge', 'topic')
  run('add', '.')
  const list = items()
  assert.deepEqual(list.map(item => item.kind), ['mergedTree'])
  assert.equal(list.find(item => item.action === 'Remove').path.split('/').at(-1), 'linked')
  run('remote', 'add', 'origin', '.')
  run('update-ref', 'refs/remotes/origin/main', 'HEAD~1')
  run('branch', '--set-upstream-to=origin/main', 'main')
  assert.deepEqual(items().map(item => item.kind), ['mergedTree', 'push'])
  writeFileSync(join(linked, 'edit.txt'), 'edit')
  assert.deepEqual(items().map(item => item.kind), ['push'], 'edits hide the removal')
  rmSync(join(linked, 'edit.txt'))
  run('worktree', 'lock', linked)
  assert.deepEqual(items().map(item => item.kind), ['push'])
  run('switch', '--detach')
  assert.deepEqual(items().map(item => item.title), ['main has 2 unpushed commits'], 'looking at a commit risks nothing')
  commit(root, 'Loose')
  assert.equal(items()[0].title, '1 commit on no branch')
})

test('reminders cover pulling, unpushed main elsewhere, local branches and deleted upstreams', t => {
  const { root, git, run } = fixture(t)
  const items = () => inspect(root, git).reminders.map(item => [item.title, item.action])
  const commit = message => run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'commit', '--allow-empty', '-m', message)
  run('remote', 'add', 'origin', '.')
  assert.deepEqual(items(), [['No upstream for main', '']])
  commit('two')
  run('update-ref', 'refs/remotes/origin/main', 'HEAD')
  run('branch', '--set-upstream-to=origin/main', 'main')
  run('reset', '--soft', 'HEAD~1')
  assert.deepEqual(items(), [['Pull 1 commit', 'Pull']])
  commit('mine')
  run('switch', '-c', 'topic')
  assert.deepEqual(items(), [['main has diverged', '']])
  run('update-ref', 'refs/remotes/origin/main', 'main~1')
  commit('topic work')
  assert.deepEqual(items(), [['main has 1 unpushed commit', '']], 'a local topic needs no upstream')
  run('update-ref', 'refs/remotes/origin/main', 'main')
  run('branch', 'landed', 'main~1')
  run('update-ref', 'refs/remotes/origin/landed', 'landed')
  run('branch', '--set-upstream-to=origin/landed', 'landed')
  run('update-ref', '-d', 'refs/remotes/origin/landed')
  assert.deepEqual(items(), [['landed is merged and its upstream is gone', '']])
  const detail = () => inspect(root, git).reminders.find(item => item.kind === 'gone').detail
  assert.match(detail(), /safe to delete/)
  run('switch', '-f', 'landed')
  assert.match(detail(), /still has this branch checked out/)
})

test('reminders cover unfinished operations and worktrees whose folder is gone', t => {
  const { root, base, git, run } = fixture(t)
  const at = (...args) => run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', ...args)
  const items = () => inspect(root, git).reminders.map(item => [item.title, item.action])
  run('restore', '.')
  run('switch', '-c', 'side')
  writeFileSync(join(root, 'side.txt'), 'side')
  run('add', '.')
  at('commit', '-m', 'Side')
  run('switch', 'main')
  at('commit', '--allow-empty', '-m', 'Main')
  at('merge', '--no-ff', '--no-commit', 'side')
  assert.deepEqual(items()[0], ['Finish the merge', 'Changes'])
  run('merge', '--abort')
  at('cherry-pick', '--no-commit', 'side')
  run('update-ref', 'CHERRY_PICK_HEAD', 'side')
  assert.deepEqual(items()[0], ['Finish the cherry-pick or revert', 'Changes'])
  run('reset', '--hard')
  run('branch', '-D', 'side')
  assert.deepEqual(items(), [])
  run('worktree', 'add', '-b', 'lost', join(base, 'lost'))
  rmSync(join(base, 'lost'), { recursive: true })
  assert.deepEqual(items(), [['Review missing worktrees', '']])
})

test('reminders understand rebases, stacks, squash merges and detached worktrees', t => {
  const { root, base, git, run } = fixture(t)
  const at = (dir, ...args) => execFileSync(git, ['-C', dir, '-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', ...args], { windowsHide: true, stdio: 'pipe' })
  const commit = (name, body = name, dir = root) => {
    writeFileSync(join(dir, name), body)
    at(dir, 'add', '--', name)
    at(dir, 'commit', '-m', name)
  }
  const items = (dir = root) => inspect(dir, git).reminders.map(item => item.title)
  run('restore', '.')

  const linked = join(base, 'linked')
  run('worktree', 'add', '-b', 'topic', linked)
  commit('same.txt', 'topic', linked)
  commit('same.txt', 'main')
  assert.throws(() => at(linked, 'rebase', 'main'))
  assert.deepEqual(items(), [], 'a branch being rebased is in use')
  assert.deepEqual(items(linked), ['Review conflicts'])
  at(linked, 'rebase', '--abort')
  run('worktree', 'remove', linked)
  run('branch', '-D', 'topic')

  const fresh = join(base, 'fresh')
  run('worktree', 'add', '-b', 'fresh', fresh)
  commit('a.txt')
  at(fresh, 'rebase', 'main')
  commit('b.txt')
  assert.deepEqual(items(), [], 'rebasing an unused worktree is not work')
  at(fresh, 'switch', '--detach')
  assert.deepEqual(items(), [])
  commit('loose.txt', 'loose', fresh)
  assert.deepEqual(items(), ['1 commit on no branch in fresh'])
  run('worktree', 'remove', fresh)
  run('branch', '-D', 'fresh')

  run('switch', '-c', 'one')
  commit('one.txt')
  run('switch', '-c', 'two')
  commit('two.txt')
  run('branch', 'backup/two')
  assert.deepEqual(items(), [], 'the open branch builds on one')
  run('switch', 'main')
  assert.deepEqual(items(), ['two has 2 commits not in main'])
  run('merge', '--squash', 'two')
  assert.deepEqual(items(), ['two has 2 commits not in main'], 'not committed yet')
  at(root, 'commit', '-m', 'Squash')
  assert.deepEqual(items(), [], 'squashed')
  commit('two.txt', 'changed later')
  assert.deepEqual(items(), [], 'later edits do not bring it back')
})

test('recent branches with commits missing from the base are reminded until their work lands', t => {
  const { root, base, git, run } = fixture(t)
  const titles = () => inspect(root, git).reminders.filter(item => item.kind === 'unmerged').map(item => item.title)
  const commit = (name, days = 0) => {
    writeFileSync(join(root, name), name)
    run('add', '--', name)
    const date = Math.floor(Date.now() / 1000) - days * 86400 + ' +0000'
    execFileSync(git, ['-C', root, '-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false',
      'commit', '-m', name], { windowsHide: true, env: { ...process.env, GIT_COMMITTER_DATE: date } })
  }
  run('restore', '.')
  run('switch', '-c', 'old')
  commit('old.txt', 8)
  run('switch', '-c', 'topic', 'main')
  commit('one.txt')
  assert.deepEqual(titles(), [], 'the open branch is still in use')
  run('switch', 'main')
  assert.deepEqual(titles(), ['topic has 1 commit not in main'])
  run('switch', 'topic')
  commit('two.txt')
  run('switch', 'main')
  commit('main.txt')
  assert.deepEqual(titles(), ['topic has 2 commits not in main'])
  const linked = join(base, 'linked')
  run('worktree', 'add', linked, 'topic')
  assert.deepEqual(titles(), [], 'a linked worktree may still be working on it')
  run('worktree', 'remove', linked)
  run('update-ref', 'refs/remotes/origin/main', 'topic')
  assert.deepEqual(titles(), [], 'merged on the remote')
  run('update-ref', '-d', 'refs/remotes/origin/main')
  assert.equal(titles().length, 1)
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'cherry-pick', 'topic~1', 'topic')
  assert.deepEqual(titles(), [], 'copied to main')
})

test('removing a merged worktree checks changes, locks and the confirmed tip before deleting both', t => {
  const { root, base, git, run, path } = fixture(t)
  const linked = join(base, 'linked folder')
  run('worktree', 'add', '-b', 'topic', linked)
  run('-C', linked, '-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false',
    'commit', '--allow-empty', '-m', 'Work')
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'merge', '--no-ff', '-m', 'Merge', 'topic')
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

test('fetch forgets branches deleted on the remote but never prunes local branches or tags', t => {
  const { root, base, git, run } = fixture(t)
  const at = (dir, ...args) => execFileSync(git, ['-C', dir, '-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', ...args], { windowsHide: true, stdio: 'pipe', encoding: 'utf8' }).trim()
  const server = join(base, 'server.git')
  // Newer Git also records the remote's default branch while fetching.
  const refs = () => at(root, 'for-each-ref', '--format=%(refname)').split('\n').filter(ref => ref !== 'refs/remotes/origin/HEAD')
  run('restore', '.')
  run('init', '--bare', '-b', 'main', server)
  run('remote', 'add', 'origin', server)
  run('branch', 'topic')
  at(root, 'push', '-u', 'origin', 'main', 'topic')
  run('tag', 'mine')
  // Leave the developer's own Git settings out of it.
  run('config', 'fetch.prune', 'false')
  run('config', 'fetch.pruneTags', 'false')
  for (const automatic of [false, true]) {
    at(server, 'update-ref', 'refs/heads/topic', 'main')
    at(root, 'fetch')
    assert.ok(refs().includes('refs/remotes/origin/topic'))
    at(server, 'update-ref', '-d', 'refs/heads/topic')
    write({ root, action: 'fetch', automatic }, git)
    assert.deepEqual(refs(), ['refs/heads/main', 'refs/heads/topic', 'refs/remotes/origin/main', 'refs/tags/mine'])
  }
  assert.match(inspect(root, git).reminders[0].title, /topic is merged and its upstream is gone/)
  run('tag', '1.0.0')
  at(root, 'push', 'origin', '1.0.0')
  const old = at(root, 'rev-parse', '1.0.0')
  const moved = at(server, 'commit-tree', 'main^{tree}', '-p', 'main', '-m', 'Next')
  at(server, 'update-ref', 'refs/tags/1.0.0', moved)
  write({ root, action: 'fetch', automatic: true }, git)
  assert.equal(at(root, 'rev-parse', '1.0.0'), old, 'the background leaves existing tags alone')
  write({ root, action: 'fetch' }, git)
  assert.equal(at(root, 'rev-parse', '1.0.0'), moved, 'Fetch follows a moved tag')
  assert.ok(refs().includes('refs/tags/mine'), 'Fetch keeps local tags')
  // These fetch over local refs, so everything the remote lacks would go.
  run('config', '--add', 'remote.origin.fetch', '+refs/tags/*:refs/tags/*')
  write({ root, action: 'fetch' }, git)
  assert.ok(refs().includes('refs/tags/mine'))
  run('switch', '--detach')
  run('config', '--unset-all', 'remote.origin.fetch')
  run('config', 'remote.origin.fetch', '+refs/heads/*:refs/heads/*')
  write({ root, action: 'fetch' }, git)
  assert.ok(refs().includes('refs/heads/topic'))
})

test('removing a merged worktree can also delete its own remote branch, and nothing else', t => {
  const { root, base, git, run } = fixture(t)
  const at = (dir, ...args) => execFileSync(git, ['-C', dir, '-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', ...args], { windowsHide: true, stdio: 'pipe', encoding: 'utf8' }).trim()
  const server = join(base, 'server.git')
  const linked = join(base, 'linked')
  const heads = () => at(server, 'for-each-ref', '--format=%(refname:short)', 'refs/heads').split('\n')
  const item = () => inspect(root, git).reminders.find(item => item.kind === 'mergedTree')
  const remove = (cleanup, also) => write({ root, action: 'remove', cleanup: { ...cleanup, alsoRemote: also } }, git)
  run('restore', '.')
  run('init', '--bare', '-b', 'main', server)
  run('remote', 'add', 'origin', server)
  at(root, 'push', '-u', 'origin', 'main')
  // As "git worktree add -b topic linked origin/main" does, track the base.
  run('worktree', 'add', '-b', 'topic', linked, 'origin/main')
  at(linked, 'commit', '--allow-empty', '-m', 'Work')
  at(root, 'merge', '--no-ff', '-m', 'Merge', 'topic')
  at(root, 'push', 'origin', 'main')
  assert.equal(at(linked, 'rev-parse', '--abbrev-ref', '@{upstream}'), 'origin/main')
  assert.equal(item().remote, null, 'never offer the base')
  assert.throws(() => remove(item(), true), /Nothing was removed/)

  at(linked, 'push', '-u', 'origin', 'topic')
  assert.deepEqual(item().remote, { name: 'origin', ref: 'refs/heads/topic', oid: at(linked, 'rev-parse', 'HEAD') })
  at(root, 'update-ref', 'refs/remotes/origin/main', 'main~1')
  assert.equal(item().remote, null, 'the base on the remote lacks the work')
  at(root, 'fetch', 'origin')

  // Someone else pushed to the branch since the last fetch.
  const shown = item()
  const tip = at(server, 'rev-parse', 'topic')
  at(server, 'update-ref', 'refs/heads/topic', at(server, 'commit-tree', 'topic^{tree}', '-p', 'topic', '-m', 'Theirs'))
  assert.throws(() => remove(shown, true), /Nothing was removed. Could not delete topic on origin/)
  assert.ok(existsSync(linked) && heads().includes('topic') && inspect(root, git).branches.includes('topic'))
  at(server, 'update-ref', 'refs/heads/topic', tip)

  // From an unrelated branch, so that only the base contains the work.
  run('switch', '-c', 'elsewhere', 'main~1')
  remove(item(), true)
  assert.equal(existsSync(linked), false)
  assert.deepEqual(heads(), ['main'])
  assert.ok(!inspect(root, git).branches.includes('topic'))

  run('switch', 'main')
  run('worktree', 'add', '-b', 'kept', linked)
  at(linked, 'commit', '--allow-empty', '-m', 'More')
  at(linked, 'push', '-u', 'origin', 'kept')
  at(root, 'merge', '--no-ff', '-m', 'Merge', 'kept')
  at(root, 'push', 'origin', 'main')
  remove(item(), false)
  assert.equal(existsSync(linked), false)
  assert.deepEqual(heads(), ['kept', 'main'], 'the remote branch stays unless chosen')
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
      { encoding: 'utf8', timeout: 120000, windowsHide: true,
        env: { ...process.env, CLAUDE_CONFIG_DIR: join(base, 'claude') } })
    assert.match(stdout, /PASS live repositories/)
  })
  await Promise.all(['refresh', 'steps', 'previews', 'fetch', 'remote', 'shortcuts'].map(live))
})
