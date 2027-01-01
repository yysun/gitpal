import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
import { addToDesktop, macShortcut } from '../bin/desktop.mjs'

function fixture(t) {
  const base = mkdtempSync(join(tmpdir(), "GitPal's test é "))
  t.after(() => rmSync(base, { recursive: true, force: true, maxRetries: 4 }))
  const desktop = join(base, 'Desktop')
  mkdirSync(desktop)
  return { desktop, base }
}

test('native shortcut installs once outside the repository', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const options = fixture(t)
  assert.match(addToDesktop(options), /Created/)
  assert.match(addToDesktop(options), /Already installed/)
  if (process.platform === 'win32') {
    const link = readFileSync(join(options.desktop, 'GitPal.lnk'))
    assert.equal(link.readUInt32LE(), 76)
    assert.ok(link.includes(Buffer.from('--yes "github:yysun/gitpal#semver:1.x"', 'utf16le')))
  }
})

test('desktop installer leaves unrelated files intact', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const options = fixture(t)
  const file = join(options.desktop, process.platform === 'win32' ? 'GitPal.lnk' : 'GitPal.app')
  writeFileSync(file, 'mine')
  assert.throws(() => addToDesktop(options))
  assert.equal(readFileSync(file, 'utf8'), 'mine')
})

test('macOS bundle quotes paths, supplies Finder PATH and includes an icon', t => {
  const { desktop } = fixture(t)
  const install = () => macShortcut(desktop, "/Users/Jo's Mac/GitPal", '/opt/node/bin', '/opt/git/bin')
  assert.match(install(), /Created/)
  assert.match(install(), /Already installed/)
  const contents = join(desktop, 'GitPal.app', 'Contents')
  const script = readFileSync(join(contents, 'MacOS', 'GitPal'), 'utf8')
  assert.ok(script.includes("cd '/Users/Jo'\\''s Mac/GitPal'"))
  assert.ok(script.includes('/opt/node/bin:/opt/git/bin'))
  assert.ok(script.includes('exec npx --yes "github:yysun/gitpal#semver:1.x"'))
  assert.match(readFileSync(join(contents, 'Info.plist'), 'utf8'), /CFBundleExecutable/)
  assert.equal(readFileSync(join(contents, 'Resources', 'gitpal.icns')).toString('ascii', 0, 4), 'icns')
})
