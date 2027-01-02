// Exercise worktree reads and the launcher handshake without downloading Godot.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { copyFileSync, mkdtempSync, mkdirSync, rmSync, readFileSync, writeFileSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, delimiter } from 'node:path'
import { fileURLToPath } from 'node:url'
import { parse } from 'smol-toml'
import { addToCodex } from '../bin/codex.mjs'
import { setTimeout as wait } from 'node:timers/promises'
import { findGit, inspect, supported } from '../bin/repo.mjs'
import { serialized, openWindow, acknowledge } from '../bin/window.mjs'

function temp(t) {
  const path = mkdtempSync(join(tmpdir(), 'GitPal é 测试 '))
  t.after(() => rmSync(path, { recursive: true, force: true, maxRetries: 4 }))
  return path
}

test('bare CLI adds the shortcut before launch, while --open bypasses setup', t => {
  // Isolate the entry point from the real apps folder and engine.
  const cwd = temp(t)
  const bin = join(cwd, 'bin')
  mkdirSync(bin)
  const cli = join(bin, 'gitpal.mjs')
  copyFileSync(new URL('../bin/gitpal.mjs', import.meta.url), cli)
  writeFileSync(join(cwd, 'package.json'), '{"version":"test"}')
  writeFileSync(join(bin, 'apps.mjs'), `
    export const addToApps = () => "Installed shortcut"
  `)
  writeFileSync(join(bin, 'repo.mjs'), `
    export function supported() {}
    export function findGit() {}
    export function repository() {}
    export function watcherPath() {}
    export function initial(root) { return { root } }
  `)
  writeFileSync(join(bin, 'window.mjs'), `
    export function serialized() { return "viewer" }
    export function openWindow() {}
  `)
  mkdirSync(join(cwd, 'node_modules', 'godotpal'), { recursive: true })
  writeFileSync(join(cwd, 'node_modules', 'godotpal', 'index.js'), 'exports.launch = () => {}')
  const run = (...args) => execFileSync(process.execPath, [cli, ...args], {
    cwd, windowsHide: true, encoding: 'utf8', timeout: 10000, stdio: 'pipe'
  })
  assert.match(run(), /^Installed shortcut\r?\nGitPal viewer/)
  for (const flag of ['--add-to-apps', '--add-to-desktop']) {
    const installed = run(flag)
    assert.match(installed, /Installed shortcut/)
    assert.doesNotMatch(installed, /GitPal viewer/)
  }
  assert.match(run('--open'), /^GitPal viewer/)
  writeFileSync(join(bin, 'apps.mjs'), 'export function addToApps() { throw Error("Conflict") }')
  assert.match(run(), /^GitPal viewer/)
  assert.throws(() => run('--unknown'), /Usage/)
  writeFileSync(join(cwd, 'package.json'), '{"version":"test","dependencies":{"godotpal":"1","gitpal-absent":"1"}}')
  assert.throws(() => run('--open'), /Missing packages: gitpal-absent\. Run npm ci/)
})

test('Claude setup installs a manual personal skill outside Git and protects custom commands', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const cwd = temp(t)
  const config = join(cwd, 'Claude config')
  const cli = fileURLToPath(new URL('../bin/gitpal.mjs', import.meta.url))
  const run = (...args) => execFileSync(process.execPath, [cli, '--add-to-claude', ...args], {
    cwd, env: { ...process.env, CLAUDE_CONFIG_DIR: config }, windowsHide: true,
    encoding: 'utf8', timeout: 10000, stdio: 'pipe'
  })
  assert.throws(() => run('extra'), /Usage/)
  assert.equal(existsSync(config), false)
  assert.match(run(), /Installed/)
  const file = join(config, 'skills', 'gitpal', 'SKILL.md')
  const first = readFileSync(file, 'utf8')
  assert.match(first, /^---\nname: gitpal\n/)
  assert.match(first, /^disable-model-invocation: true$/m)
  assert.match(first, /^npx --yes "github:yysun\/gitpal#semver:1\.x" --open$/m)
  assert.match(run(), /already installed/)
  writeFileSync(file, first.replace(' --open', ''))
  assert.match(run(), /Updated/)
  assert.equal(readFileSync(file, 'utf8'), first)
  writeFileSync(file, 'custom skill')
  assert.throws(() => run(), /different .* skill/)
  assert.equal(readFileSync(file, 'utf8'), 'custom skill')
  mkdirSync(join(config, 'commands'))
  const legacy = join(config, 'commands', 'gitpal.md')
  writeFileSync(legacy, 'custom command')
  assert.throws(() => run(), /command already exists/)
  assert.equal(readFileSync(legacy, 'utf8'), 'custom command')
})

test('Codex setup from a subdirectory adds one action without launching the viewer', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const root = temp(t)
  const cwd = join(root, 'nested')
  mkdirSync(cwd)
  execFileSync(findGit(), ['init', '-q'], { cwd: root, windowsHide: true })
  const cli = fileURLToPath(new URL('../bin/gitpal.mjs', import.meta.url))
  const run = () => execFileSync(process.execPath, [cli, '--add-to-codex'], {
    cwd, windowsHide: true, encoding: 'utf8', timeout: 10000
  })
  assert.match(run(), /Added/)
  const file = join(root, '.codex', 'environments', 'environment.toml')
  const first = readFileSync(file, 'utf8')
  const { actions } = parse(first)
  assert.equal(actions.length, 1)
  assert.deepEqual({ ...actions[0] }, { name: 'GitPal', icon: 'run', command: 'npx --yes "github:yysun/gitpal#semver:1.x" --open' })
  assert.match(run(), /already configured/)
  writeFileSync(file, first.replace(' --open', ''))
  assert.match(run(), /Updated/)
  assert.equal(readFileSync(file, 'utf8'), first)
})

test('Codex setup preserves existing content and refuses conflicts or invalid TOML', t => {
  const root = temp(t)
  const dir = join(root, '.codex', 'environments')
  mkdirSync(dir, { recursive: true })
  const file = join(dir, 'environment.toml')
  const original = '# custom\r\n[setup]\r\nscript = "npm ci"\r\n[[actions]]\r\nname = "Test"\r\ncommand = "npm test"'
  writeFileSync(file, original)
  addToCodex(root)
  const updated = readFileSync(file, 'utf8')
  assert.ok(updated.startsWith(original + '\r\n'))
  assert.deepEqual(parse(updated).actions.map(a => a.name), ['Test', 'GitPal'])
  for (const input of [original.replace('Test', 'GitPal'), '[broken', 'actions = []']) {
    writeFileSync(file, input)
    assert.throws(() => addToCodex(root))
    assert.equal(readFileSync(file, 'utf8'), input)
  }
})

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
