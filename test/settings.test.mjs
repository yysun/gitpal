// Run the actual settings reader and window against disposable local preferences.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'

const reader = join(process.cwd(), 'bin/reader.mjs')
const engine = process.env.GITPAL_TEST_ENGINE
function temporary(t) {
  const dir = mkdtempSync(join(tmpdir(), 'gitpal settings '))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  return dir
}

test('background reader rejects unsupported, broken and oversized files', t => {
  const dir = temporary(t)
  for (const [file, data] of [['bad.jpg', 'bad'], ['wrong.svg', '<svg/>'], ['large.png', Buffer.alloc(8*1024*1024+1)]]) {
    const path = join(dir, file)
    writeFileSync(path, data)
    const request = Buffer.from(JSON.stringify({ action: 'background', path })).toString('base64')
    const output = execFileSync(process.execPath, [reader, request], { encoding: 'utf8' })
    assert.ok(JSON.parse(Buffer.from(output, 'base64')).error)
  }
})

test('Godot projected settings and independent preferences', { skip: !engine }, t => {
  const dir = temporary(t)
  const output = execFileSync(engine, ['--headless', '--path', 'app', '--log-file', join(dir, 'settings.log'),
    '--script', '../test/settings.gd', '--', process.execPath, reader, dir], { encoding: 'utf8', timeout: 30000 })
  assert.match(output, /Settings passed/)
})
