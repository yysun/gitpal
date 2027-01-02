// Exercise desktop setup in temporary folders without touching the user's desktop.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { existsSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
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
    const file = join(options.desktop, 'GitPal.lnk')
    const link = readFileSync(file)
    assert.equal(link.readUInt32LE(), 76)
    assert.ok(link.includes(Buffer.from('--yes "github:yysun/gitpal#semver:1.x" --open', 'utf16le')))
    execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', `
      $link = (New-Object -ComObject WScript.Shell).CreateShortcut($env:TEST_LINK)
      $link.Arguments = $link.Arguments -replace ' --open$', ''
      $link.Save()
    `], { windowsHide: true, env: { ...process.env, TEST_LINK: file } })
    assert.match(addToDesktop(options), /Updated/)
    assert.match(addToDesktop(options), /Already installed/)
  }
})

test('setup recreates a deleted shortcut without an installation marker', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const options = fixture(t)
  const file = join(options.desktop, process.platform === 'win32' ? 'GitPal.lnk' : 'GitPal.app')
  assert.match(addToDesktop(options), /Created/)
  assert.equal(existsSync(join(options.base, 'GitPal', 'Desktop', 'installed')), false)
  rmSync(file, { recursive: true })
  assert.match(addToDesktop(options), /Created/)
  assert.ok(existsSync(file))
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
  assert.ok(script.includes('exec npx --yes "github:yysun/gitpal#semver:1.x" --open'))
  const launcher = join(contents, 'MacOS', 'GitPal')
  writeFileSync(launcher, script.replace(' --open', ''))
  assert.match(install(), /Updated/)
  assert.equal(readFileSync(launcher, 'utf8'), script)
  assert.match(readFileSync(join(contents, 'Info.plist'), 'utf8'), /CFBundleExecutable/)
  assert.equal(readFileSync(join(contents, 'Resources', 'gitpal.icns')).toString('ascii', 0, 4), 'icns')
})
