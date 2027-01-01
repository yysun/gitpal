// Simulate both install layouts without reading the user's actual extensions.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
import { discoverThemes } from '../bin/themes.mjs'

function setup(t, platform) {
  const home = mkdtempSync(join(tmpdir(), 'gitpal discover '))
  t.after(() => rmSync(home, { recursive: true, force: true }))
  const env = { LOCALAPPDATA: join(home, 'Local'), ProgramFiles: join(home, 'Program Files') }
  const applications = join(home, 'Applications-global')
  const mac = 'Visual Studio Code.app/Contents/Resources/app/extensions'
  const user = join(home, '.vscode/extensions')
  const system = platform === 'win32' ? join(env.ProgramFiles, 'Microsoft VS Code/resources/app/extensions') : join(applications, mac)
  const personal = platform === 'win32' ? join(env.LOCALAPPDATA, 'Programs/Microsoft VS Code/abc0012345/resources/app/extensions') : join(home, 'Applications', mac)
  return { home, env, user, system, personal, scan: () => discoverThemes({ platform, home, env, applications }).items }
}

function extension(root, name, version = '1.0', extra = []) {
  const folder = join(root, name + '-' + version)
  mkdirSync(join(folder, 'themes'), { recursive: true })
  const json = (file, value) => writeFileSync(join(folder, file), JSON.stringify(value))
  json('package.json', { publisher: 'sample', name, version, contributes: { themes: [
    { path: './themes/main.json', label: '%title%' }, ...extra
  ] } })
  json('package.nls.json', { title: name + ' ' + version })
  json('themes/main.json', { colors: { 'editor.background': '#123' } })
  return folder
}

for (const platform of ['win32', 'darwin']) {
  test(platform + ' discovers both installs, localized themes and the latest user extension', t => {
    const { user, system, personal, env, scan, home } = setup(t, platform)
    assert.deepEqual(scan(), [])
    extension(system, 'A')
    extension(personal, 'B')
    extension(user, 'C', '1.9')
    const folder = extension(user, 'C', '1.10', [
      { path: 'themes/other.jsonc', label: 'Other', uiTheme: 'vs' },
      { path: 'themes/sparse.json', label: 'Sparse', uiTheme: 'hc-light' }
    ])
    writeFileSync(join(folder, 'themes/other.jsonc'), '{"include":"main.json","colors":{"foreground":"#abc",}}')
    writeFileSync(join(folder, 'themes/sparse.json'), '{"colors":{"foreground":"#000"}}')
    const items = scan()
    assert.deepEqual(items.map(i => i.name), ['A 1.0', 'B 1.0', 'C 1.10', 'Other', 'Sparse'])
    assert.equal(items[4].colors['editor.background'], '#ffffff')
    assert.deepEqual(items[3].colors, { 'editor.background': '#123', foreground: '#abc' })
    env.VSCODE_EXTENSIONS = join(home, 'Custom')
    extension(env.VSCODE_EXTENSIONS, 'X')
    assert.deepEqual(scan().map(i => i.name), ['A 1.0', 'B 1.0', 'X 1.0'])
  })
}

test('broken manifests, path escapes, linked folders and missing files are isolated', t => {
  const { user, home, scan } = setup(t, 'win32')
  const outside = extension(home, 'outside')
  const bad = extension(user, 'bad')
  writeFileSync(join(bad, 'package.json'), '{')
  const valid = extension(user, 'valid', '1.0', [null, ...[
    '../../outside-1.0/themes/main.json', '..\\..\\outside-1.0\\themes\\main.json',
    join(outside, 'themes/main.json'), 'linked/main.json', 'missing.json', 'https://example.com/a.json'
  ].map(path => ({ path }))])
  symlinkSync(join(outside, 'themes'), join(valid, 'linked'), 'junction')
  symlinkSync(outside, join(user, 'linked-extension'), 'junction')
  assert.deepEqual(scan().map(i => i.name), ['valid 1.0'])
})

const engine = process.env.GITPAL_TEST_ENGINE
test('Godot previews, dismisses and saves discovered themes', { skip: !engine }, t => {
  const { home, user } = setup(t, 'win32')
  const folder = extension(user, 'FixtureNight', '1.0', [{ path: 'themes/day.json', label: 'FixtureDay' }])
  writeFileSync(join(folder, 'themes/day.json'), '{"colors":{"editor.background":"#fff"}}')
  const output = execFileSync(engine, ['--headless', '--path', 'app', '--log-file', join(home, 'picker.log'),
    '--script', '../test/theme_picker.gd', '--', process.execPath, join(process.cwd(), 'bin/reader.mjs'), home],
  { encoding: 'utf8', timeout: 30000, env: { ...process.env, VSCODE_EXTENSIONS: user } })
  assert.match(output, /Theme picker passed/)
})
