// Exercise worktree reads and the launcher handshake without downloading Godot.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, rmSync, readFileSync, writeFileSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, delimiter } from 'node:path'
import { setTimeout as wait } from 'node:timers/promises'
import { findGit, inspect, supported } from '../bin/repo.mjs'
import { serialized, openWindow, acknowledge } from '../bin/window.mjs'

function temp(t) {
  const path = mkdtempSync(join(tmpdir(), 'GitPal é 测试 '))
  t.after(() => rmSync(path, { recursive: true, force: true, maxRetries: 4 }))
  return path
}

test('preflight rejects unsupported hosts, missing Git and nonrepositories', t => {
  supported('win32', 'x64')
  supported('darwin', 'arm64')
  supported('darwin', 'x64')
  assert.throws(() => supported('win32', 'arm64'), /Windows x64/)
  assert.throws(() => findGit(''), /Install Git/)
  assert.throws(() => inspect(temp(t)), /inside a Git worktree/)
})

test('nested worktree, decoys, unborn, index preservation, detached linked tree', t => {
  const base = temp(t)
  const root = join(base, 'repo')
  const nested = join(root, 'nested')
  const local = join(root, 'node_modules', '.bin')
  const git = findGit()
  const run = (...args) => execFileSync(git, args, { cwd: root, windowsHide: true })
  mkdirSync(nested, { recursive: true })
  mkdirSync(local, { recursive: true })
  run('init', '-b', 'main')
  for (const dir of [root, local]) writeFileSync(join(dir, process.platform === 'win32' ? 'git.exe' : 'git'), 'decoy')
  assert.equal(findGit([local, root, process.env.PATH].join(delimiter), nested), git)
  const file = join(root, 'project.godot')
  writeFileSync(file, 'decoy')
  const first = inspect(nested)
  assert.match(first.label, /main · unborn/)
  assert.equal(first.history, '')
  assert.match(first.status, /project.godot/)
  run('add', 'project.godot')
  run('-c', 'user.name=Tester', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'commit', '-m', 'first')
  writeFileSync(file, 'changed')
  run('config', 'core.fsmonitor', 'touch sentinel')
  run('config', 'filter.local.clean', 'touch sentinel')
  writeFileSync(join(root, '.gitattributes'), '* filter=local\n')
  const index = join(root, '.git', 'index')
  const before = readFileSync(index)
  const snapshot = inspect(nested)
  assert.equal(snapshot.root, first.root)
  assert.match(snapshot.history, /first/)
  assert.match(snapshot.status, /\.M  project.godot/)
  assert.deepEqual(readFileSync(index), before)
  assert.equal(existsSync(join(root, 'sentinel')), false)
  run('config', '--unset', 'core.fsmonitor')
  const other = join(base, 'linked')
  run('worktree', 'add', '-q', '--detach', other)
  assert.match(inspect(other).label, /Detached HEAD/)
  assert.notEqual(inspect(other).root, first.root)
})

test('early exit or missing frame fails and clears the snapshot', async t => {
  const dir = temp(t)
  await assert.rejects(openWindow(dir, {}, async () => ({ pid: 42, exitCode: 0, kill() {} })), /first frame/)
  assert.equal(existsSync(join(dir, 'snapshot.json')), false)
  await assert.rejects(acknowledge(join(dir, 'ack'), 'x', () => true, 1), /respond/)
})

test('two callers serialize, recover stale state and report existing version', async t => {
  t.mock.method(process, 'kill', () => { throw Object.assign(Error(), { code: 'EPERM' }) })
  const base = temp(t)
  let starts = 0
  const call = version => serialized(base, 'root', dir => {
    if (!starts) writeFileSync(join(dir, 'owner'), 'stale')
    return openWindow(dir, { version }, async ([, token]) => {
      starts++
      await wait(50)
      writeFileSync(join(dir, 'ack'), token)
      const timer = setInterval(() => {
        if (existsSync(join(dir, 'focus'))) {
          writeFileSync(join(dir, 'ack'), readFileSync(join(dir, 'focus'), 'utf8').split('\n')[1])
          clearInterval(timer)
        }
      }, 15)
      t.after(() => clearInterval(timer))
      return { pid: process.pid, exitCode: null, signalCode: null, unref() {} }
    })
  })
  const versions = await Promise.all([call('1'), call('2')])
  assert.equal(versions[0], versions[1])
  assert.equal(starts, 1)
})

test('a recycled protected PID cannot keep a dead window alive', async t => {
  const dir = temp(t)
  writeFileSync(join(dir, 'owner'), 'a'.repeat(36) + '\n42\nold')
  t.mock.method(process, 'kill', () => { throw Object.assign(Error(), { code: 'EPERM' }) })
  await assert.rejects(openWindow(dir, {}, async () => { throw Error('replacement attempted') }), /replacement attempted/)
})
