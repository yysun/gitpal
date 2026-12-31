// Real Git and filesystem boundaries for the workspace reader.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, rmSync, writeFileSync, symlinkSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { initial, inspect, detail, findGit } from '../bin/repo.mjs'

export function fixture(t) {
  const base = mkdtempSync(join(tmpdir(), 'GitPal é 测试 '))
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

test('literal paths, root changes, guarded previews and external diff isolation', t => {
  const { root, other, git, path, run } = fixture(t)
  run('config', 'diff.external', 'touch sentinel')
  const snapshot = inspect(root)
  const read = (action, name = path) => detail({ root, action, path: name, oid: snapshot.commits[0].oid }, git)
  assert.deepEqual(snapshot.working, [[path, '.M']])
  assert.deepEqual(read('changes').changes, [[path, 'A']])
  assert.match(read('diff').text, /\+original/)
  assert.equal(existsSync(join(root, 'sentinel')), false)
  assert.equal(read('file').text, 'modified')
  assert.throws(() => read('file', '../B/new.txt'))
  assert.throws(() => read('file', 'missing'))
  symlinkSync(other, join(root, 'link'), 'junction')
  assert.match(read('file', 'link/new.txt').text, /disabled/)
  writeFileSync(join(root, path), Buffer.alloc(8))
  assert.match(read('file').text, /Binary/)
  assert.throws(() => detail({ root, action: 'changes', oid: '--help' }, git))
})

test('outside Git starts a chooser without creating metadata', t => {
  const { base, git } = fixture(t)
  assert.equal(initial(base, git).chooser, true)
  assert.equal(existsSync(join(base, '.git')), false)
  assert.throws(() => initial(join(base, 'absent'), git))
})
