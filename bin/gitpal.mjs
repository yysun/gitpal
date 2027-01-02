#!/usr/bin/env node
// Launch only the packaged project. The worktree is an input to Git, never Godot's cwd.
import { spawn } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { launch } from 'godotpal'
import { findGit, initial, repository, supported, watcherPath } from './repo.mjs'
import { serialized, openWindow } from './window.mjs'

const local = process.send && process.argv[2] === '--local'
// Ctrl+C also reaches the fork on a shared terminal. Let its supervisor disconnect it.
if (local) process.on('SIGINT', () => {})

// On Windows the engine attaches to its parent's console and keeps that window open until it exits.
// Launch from a copy of this process that has no console, and pass on its messages.
const detached = process.env.GITPAL_DETACHED === '1'
delete process.env.GITPAL_DETACHED
function launchDetached() {
  return new Promise((ok, fail) => {
    const child = spawn(process.execPath, [fileURLToPath(import.meta.url), '--open'], {
      env: { ...process.env, GITPAL_DETACHED: '1' }, detached: true, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe']
    })
    child.stdout.pipe(process.stdout)
    child.stderr.pipe(process.stderr)
    // Ctrl+C reaches only this console.
    process.once('SIGINT', () => { child.kill(); process.exit(130) })
    child.once('error', fail).once('exit', code => {
      process.exitCode = code ?? 1
      // The last messages normally arrive at once. Never wait longer for a pipe something else holds.
      setTimeout(() => process.exit(), 1000).unref()
      ok()
    })
  })
}

// A source checkout can keep an older install after a dependency is added. Previews would then fail without a reason.
function requireDependencies(dependencies = {}) {
  const { resolve } = createRequire(import.meta.url)
  const missing = Object.keys(dependencies).filter(name => {
    try { resolve(name) } catch (error) { return error.code === 'MODULE_NOT_FOUND' }
  })
  if (missing.length) throw Error('Missing packages: ' + missing.join(', ') + '. Run npm ci in the GitPal folder, then start GitPal again.')
}

async function main() {
  supported()
  // --add-to-desktop is the 1.0.0 name.
  const command = process.argv[2] === '--add-to-desktop' ? '--add-to-apps' : process.argv[2]
  if (process.argv.length > 3 || (!local && ![undefined, '--open', '--add-to-apps', '--add-to-claude', '--add-to-codex'].includes(command))) {
    throw Error('Usage: gitpal [--open | --add-to-apps | --add-to-claude | --add-to-codex]')
  }
  if (command === '--add-to-apps') {
    const { addToApps } = await import('./apps.mjs')
    console.log(addToApps())
    return
  }
  if (command === '--add-to-claude') {
    const { addToClaude } = await import('./claude.mjs')
    console.log(addToClaude())
    return
  }
  const git = findGit()
  if (command === undefined) {
    try {
      const { addToApps } = await import('./apps.mjs')
      console.log(addToApps())
    } catch (error) {
      console.warn('GitPal: shortcut setup failed. ' + error.message)
    }
  }
  if (command === '--add-to-codex') {
    const { addToCodex } = await import('./codex.mjs')
    const { root } = repository(process.cwd(), git)
    console.log(addToCodex(root))
    return
  }
  if (process.platform === 'win32' && !local && !detached) return launchDetached()
  const { version, dependencies } = JSON.parse(readFileSync(new URL('../package.json', import.meta.url)))
  requireDependencies(dependencies)
  const snapshot = { version, git, watcher: watcherPath(), node: process.execPath, helper: fileURLToPath(new URL('reader.mjs', import.meta.url)),
    ...initial(process.cwd(), git) }
  const base = process.platform === 'win32' ? process.env.LOCALAPPDATA : join(homedir(), 'Library', 'Caches')
  if (!base) throw Error('Restore LOCALAPPDATA and retry.')
  console.error('GitPal ' + version + ' · checking window for ' + snapshot.root)
  let viewer
  const running = await serialized(join(base, 'GitPal', 'windows'), snapshot.root, dir =>
    openWindow(dir, snapshot, async args => {
      console.error('Checking Godot 4.8-stable. Waiting for shared setup, downloading or importing if needed…')
      viewer = await launch({ project: fileURLToPath(new URL('../app/', import.meta.url)), version: '4.8-stable', args })
      return viewer
    }))
  console.log('GitPal ' + running + ' · ' + snapshot.root)
  if (running !== version) console.log('Close this window and rerun the command to open GitPal ' + version + '.')
  // Only the local supervisor owns a live child. A focus-only launch must never stop another viewer.
  if (local) {
    if (viewer) {
      viewer.ref()
      const stop = () => viewer.kill()
      process.once('disconnect', stop)
      if (!process.connected) stop()
      if (viewer.exitCode === null && viewer.signalCode === null) {
        await new Promise(resolve => viewer.once('exit', resolve))
      }
      if (process.connected) process.disconnect()
    } else {
      console.log('Existing window focused. Close it and restart GitPal Local to enable reload.')
    }
  }
}

try {
  await main()
} catch (error) {
  console.error('GitPal: ' + error.message)
  if (error.code) console.error('Check permissions, free space and file locks before retrying.')
  process.exitCode = 1
}
