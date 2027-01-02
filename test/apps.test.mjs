// Exercise shortcut setup in temporary folders without touching the user's apps.
import test from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
import { addToApps, macShortcut } from '../bin/apps.mjs'

function fixture(t) {
  const base = mkdtempSync(join(tmpdir(), "GitPal's test é "))
  t.after(() => rmSync(base, { recursive: true, force: true, maxRetries: 4 }))
  const apps = join(base, 'Applications')
  // Only macOS can start without the folder.
  if (process.platform === 'win32') mkdirSync(apps)
  return { apps, base }
}

test('native shortcut installs once outside the repository', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const options = fixture(t)
  assert.match(addToApps(options), /Created.*\n.*Next time/)
  assert.match(addToApps(options), /Already installed/)
  if (process.platform === 'win32') {
    const file = join(options.apps, 'GitPal.lnk')
    const link = readFileSync(file)
    assert.equal(link.readUInt32LE(), 76)
    assert.ok(link.includes(Buffer.from('--yes "github:yysun/gitpal#semver:1.x" --open', 'utf16le')))
  }
})

test('setup recreates a deleted shortcut without an installation marker', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const options = fixture(t)
  const file = join(options.apps, process.platform === 'win32' ? 'GitPal.lnk' : 'GitPal.app')
  assert.match(addToApps(options), /Created/)
  assert.equal(existsSync(join(options.base, 'GitPal', 'Desktop', 'installed')), false)
  rmSync(file, { recursive: true })
  assert.match(addToApps(options), /Created/)
  assert.ok(existsSync(file))
})

test('installer leaves unrelated files intact', {
  skip: !['win32', 'darwin'].includes(process.platform)
}, t => {
  const options = fixture(t)
  const file = join(options.apps, process.platform === 'win32' ? 'GitPal.lnk' : 'GitPal.app')
  mkdirSync(options.apps, { recursive: true })
  writeFileSync(file, 'mine')
  assert.throws(() => addToApps(options))
  assert.equal(readFileSync(file, 'utf8'), 'mine')
})

test('macOS bundle quotes paths, supplies Finder PATH and includes an icon', t => {
  const { apps } = fixture(t)
  const install = () => macShortcut(apps, "/Users/Jo's Mac/GitPal", '/opt/node/bin', '/opt/git/bin')
  assert.match(install(), /Created/)
  assert.match(install(), /Already installed/)
  const contents = join(apps, 'GitPal.app', 'Contents')
  const script = readFileSync(join(contents, 'MacOS', 'GitPal'), 'utf8')
  assert.ok(script.includes("cd '/Users/Jo'\\''s Mac/GitPal'"))
  assert.ok(script.includes('/opt/node/bin:/opt/git/bin'))
  assert.ok(script.includes('exec npx --yes "github:yysun/gitpal#semver:1.x" --open'))
  assert.match(readFileSync(join(contents, 'Info.plist'), 'utf8'), /CFBundleExecutable/)
  assert.equal(readFileSync(join(contents, 'Resources', 'gitpal.icns')).toString('ascii', 0, 4), 'icns')
})
