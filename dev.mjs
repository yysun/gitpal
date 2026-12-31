// GitPal Local supervises one launcher at a time. Fork afresh to reload Node modules too.
import { fork } from 'node:child_process'
import { watch } from 'node:fs'

let launcher
let timer
let restarting = false
let stopped = false

const watchers = ['app', 'bin'].map(dir =>
  watch(new URL('./' + dir + '/', import.meta.url), { recursive: true }, (_, path) => {
    if (path?.split(/[\\/]/).includes('.godot')) return
    clearTimeout(timer)
    timer = setTimeout(() => {
      console.log('GitPal Local · reloading…')
      if (!launcher) return start()
      restarting = true
      if (launcher.connected) launcher.disconnect()
    }, 300)
  }))

function start() {
  restarting = false
  launcher = fork(new URL('./bin/gitpal.mjs', import.meta.url), ['--local'])
  launcher.once('exit', code => {
    launcher = undefined
    if (stopped) return
    if (restarting) start()
    else if (code === 0) stop()
    else console.error('GitPal Local · waiting for a source change to retry.')
  })
}

function stop() {
  stopped = true
  clearTimeout(timer)
  for (const watcher of watchers) watcher.close()
  if (launcher?.connected) launcher.disconnect()
}

process.on('SIGINT', stop)
process.on('SIGTERM', stop)
console.log('GitPal Local · watching app/ and bin/.')
start()
