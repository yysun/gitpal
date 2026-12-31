// Measure only the resident watcher. The writer and Git viewer are outside its PID.
import { execFileSync, spawn } from 'node:child_process'
import { once } from 'node:events'
import { mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { setTimeout as wait } from 'node:timers/promises'
import { findGit, inspect, watcherPath } from '../bin/repo.mjs'

const root = realpathSync.native(mkdtempSync(join(tmpdir(), 'GitPal watch é ')))
const git = findGit()
execFileSync(git, ['init', '-q', root])
const child = spawn(watcherPath(), inspect(root, git).watchDirs, { windowsHide: true })
const done = once(child, 'exit')
const timeout = setTimeout(() => child.kill(), 45000)
let signals = 0
child.stdout.on('data', bytes => { signals += bytes.length })

function sample() {
  const pid = String(child.pid)
  if (process.platform === 'win32') {
    const script = '$p=Get-Process -Id ' + pid + '; $p.WorkingSet64; $p.TotalProcessorTime.Ticks'
    const [bytes, ticks] = execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', script],
      { encoding: 'utf8', windowsHide: true }).trim().split(/\s+/).map(Number)
    return { mib: bytes / 1048576, cpu: ticks / 10000 }
  }
  const [kb, time] = execFileSync('/bin/ps', ['-p', pid, '-o', 'rss=,time='], { encoding: 'utf8' }).trim().split(/\s+/)
  return { mib: Number(kb) / 1024, cpu: time.split(':').reduce((s, n) => s * 60 + Number(n), 0) * 1000 }
}

try {
  await Promise.race([once(child.stdout, 'data'), done.then(() => { throw Error('Watcher exited before ready') })])
  await wait(1000)
  console.log(process.platform, process.arch)
  for (const phase of ['idle', 'active']) {
    const before = sample()
    const start = performance.now()
    signals = 0
    let writes = 0
    if (phase === 'idle') await wait(10000)
    else {
      while (performance.now() - start < 17000) {
        for (let i = 0; i < 50; i++) writeFileSync(join(root, 'output.txt'), String(++writes))
        await wait(20)
      }
      await wait(1500)
    }
    const after = sample()
    const ms = performance.now() - start
    const cpu = after.cpu - before.cpu
    console.log({ phase, writes, signals, seconds: ms / 1000, startMiB: before.mib, endMiB: after.mib,
      cpuMs: cpu, percentOfOneCore: 100 * cpu / ms })
    if (signals !== (writes ? 2 : 0)) throw Error('Unexpected notification count')
  }
} finally {
  child.stdin.end()
  const [code] = await done
  clearTimeout(timeout)
  rmSync(root, { recursive: true, force: true })
  if (code !== 0) throw Error('Watcher failed to exit cleanly')
}
