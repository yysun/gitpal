#!/usr/bin/env node
// Launch only the packaged project. The worktree is an input to Git, never Godot's cwd.
import { readFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { launch } from 'godotpal'
import { findGit, initial, supported, watcherPath } from './repo.mjs'
import { serialized, openWindow } from './window.mjs'

const local = process.send && process.argv[2] === '--local'
// Ctrl+C also reaches the fork on a shared terminal. Let its supervisor disconnect it.
if (local) process.on('SIGINT', () => {})

try {
  supported()
  const { version } = JSON.parse(readFileSync(new URL('../package.json', import.meta.url)))
  const git = findGit()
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
} catch (error) {
  console.error('GitPal: ' + error.message)
  console.error('Check permissions, free space and file locks before retrying.')
  process.exitCode = 1
}
