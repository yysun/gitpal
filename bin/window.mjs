// A short-lived OS lock serializes launchers. Only the viewer holding the
// current session token may acknowledge focus or finish startup.
import { createHash, randomUUID } from 'node:crypto'
import { createServer } from 'node:net'
import { closeSync, constants, mkdirSync, openSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { setTimeout as wait } from 'node:timers/promises'

async function acquire(dir) {
  if (process.platform === 'darwin') {
    const exclusive = 0x20 // Darwin O_EXLOCK
    const fd = openSync(join(dir, 'lock'), constants.O_RDWR | constants.O_CREAT | constants.O_NONBLOCK | exclusive, 0o600)
    return () => closeSync(fd)
  }
  const server = createServer(socket => socket.destroy())
  await new Promise((ok, fail) => server.once('error', fail).listen('\\\\.\\pipe\\gitpal-' + hash(dir), ok))
  return () => server.close()
}

function hash(value) {
  return createHash('sha256').update(value).digest('hex')
}

export async function serialized(base, root, work) {
  const dir = join(base, hash(root))
  mkdirSync(dir, { recursive: true, mode: 0o700 })
  const deadline = Date.now() + 1200000
  let release
  while (!release) {
    try { release = await acquire(dir) }
    catch (error) {
      if (!['EADDRINUSE', 'EAGAIN'].includes(error.code) || Date.now() > deadline) throw error
      await wait(250)
    }
  }
  try { return await work(dir) } finally { release() }
}

function read(file) {
  try { return readFileSync(file, 'utf8') }
  catch (error) { if (error.code !== 'ENOENT') throw error }
}

function publish(file, text) {
  writeFileSync(file + '.tmp', text, { mode: 0o600 })
  renameSync(file + '.tmp', file)
}

export async function acknowledge(file, nonce, alive, timeout) {
  const deadline = Date.now() + timeout
  while (alive()) {
    if (read(file) === nonce) return true
    if (Date.now() >= deadline) throw Error('GitPal window did not respond. Check the viewer and retry.')
    await wait(75)
  }
  return false
}

export async function openWindow(dir, snapshot, start) {
  const owner = join(dir, 'owner')
  const previous = read(owner)
  if (previous) {
    const [token, pid, version] = previous.split('\n')
    if (/^[a-f0-9-]{36}$/.test(token) && /^[1-9]\d{0,9}$/.test(pid)) {
      const nonce = randomUUID()
      publish(join(dir, 'focus'), token + '\n' + nonce)
      const alive = () => {
        try { process.kill(Number(pid), 0); return true }
        catch (error) {
          if (error.code === 'EPERM') return true // Unknown liveness, require the viewer handshake.
          if (error.code === 'ESRCH') return false
          throw error
        }
      }
      try {
        if (await acknowledge(join(dir, 'ack'), nonce, alive, 5000)) return version
      } catch (error) {
        // A recycled PID has no viewer heartbeat. Never signal that process.
        if (error.code || Number(read(join(dir, 'pulse'))) > Date.now() - 4000) throw error
      }
    }
  }

  const token = randomUUID()
  const data = join(dir, 'snapshot.json')
  publish(data, JSON.stringify(snapshot))
  let child
  try {
    publish(owner, token)
    child = await start([dir, token])
    publish(owner, [token, child.pid, snapshot.version].join('\n'))
    if (!await acknowledge(join(dir, 'ack'), token,
      () => child.exitCode === null && child.signalCode === null, 30000)) {
      throw Error('GitPal exited before drawing its first frame. Check the Godot log and display.')
    }
    child.unref()
    return snapshot.version
  } catch (error) {
    child?.kill()
    rmSync(owner, { force: true })
    throw error
  } finally { rmSync(data, { force: true }) }
}
