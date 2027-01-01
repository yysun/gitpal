// Local theme files are data only, including any inherited palette.
import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, rmSync, writeFileSync, symlinkSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { readTheme } from '../bin/theme.mjs'

function fixtures(t) {
  const dir = mkdtempSync(join(tmpdir(), 'gitpal themes '))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  return (file, data) => {
    const path = join(dir, file)
    if (data !== undefined) writeFileSync(path, typeof data === 'string' || Buffer.isBuffer(data) ? data : JSON.stringify(data))
    return path
  }
}

test('JSONC preserves quoted syntax, resolves includes and overrides individual colors', t => {
  const write = fixtures(t)
  write('base.json', { name: 'Parent', colors: { foreground: '#abc', other: '#1234' } })
  write('middle.json', { include: './base.json' })
  const name = '雪 " // https://a/*b*/ ,} \\'
  const file = write('night.jsonc', '\uFEFF{ // comment\r\n"name":' + JSON.stringify(name) +
    ',"include":"middle.json","colors":{"foreground":"#12345678", /* } */}, "tokenColors":[{},],}')
  assert.deepEqual(readTheme(file), { name, colors: { foreground: '#12345678', other: '#1234' } })
  assert.equal(readTheme(write('Day.JSON', { include: 'base.json' })).name, 'Day')
})

test('reject malformed, unsupported, missing and unsafe themes', t => {
  const write = fixtures(t)
  for (const data of ['{,}', '{"colors":{"foreground":"#abc"},"x":[,]}', '{"x":1/* */2}', '{}/*',
    Buffer.from([255]), [], null, { colors: [] }, { colors: { foreground: 'blue' } }, { tokenColors: [] }]) {
    assert.throws(() => readTheme(write('bad.json', data)))
  }
  for (const include of ['../base.json', '..\\base.json', 'C:base.json', '/base.json', 'sub/base.json', {}, null]) {
    assert.throws(() => readTheme(write('bad.json', { include })), /same folder/)
  }
  assert.throws(() => readTheme(write('missing.json')), /ENOENT/)
  assert.throws(() => readTheme(write('bad.js', '{}')), /json/)
  assert.throws(() => readTheme('//server/share/theme.json'), /local/)
  symlinkSync(write(''), write('link.json'), 'junction')
  assert.throws(() => readTheme(write('bad.json', { include: 'link.json' })), /regular/)
})

test('bound file count and total bytes and stop cycles', t => {
  const write = fixtures(t)
  const base = { colors: { foreground: '#abc' } }
  write('0.json', base)
  for (let n = 1; n <= 8; n++) write(n+'.json', { include: (n-1)+'.json' })
  assert.equal(readTheme(write('7.json')).colors.foreground, '#abc')
  assert.throws(() => readTheme(write('8.json')), /8 files/)
  write('0.json', { include: '1.json' })
  assert.throws(() => readTheme(write('1.json')), /Circular/)
  write('0.json', JSON.stringify(base).padEnd(2 * 1024 * 1024))
  assert.throws(() => readTheme(write('1.json')), /2 MiB/)
})

const engine = process.env.GITPAL_TEST_ENGINE
test('Godot imports themes through the workspace reader', { skip: !engine }, t => {
  const write = fixtures(t)
  write('base.json', { colors: { 'menu.background': '#181920', 'editor.background': '#000' } })
  write('night.jsonc', '// dark\n{"include":"./base.json","colors":{"editor.background":"#121314",},}')
  write('day.json', { name: 'GitPal Original', colors: { 'editor.background': '#fff', unknown: '#aaa' } })
  write('invalid.json', '{')
  write('unsupported.json', { colors: { unknown: '#aaa' } })
  write('unsafe.json', { include: '../base.json' })
  const output = execFileSync(engine, ['--headless', '--path', 'app', '--log-file', write('engine.log'),
    '--script', '../test/theme_import.gd', '--', process.execPath, join(process.cwd(), 'bin/reader.mjs'), write('')],
  { encoding: 'utf8', timeout: 30000 })
  assert.match(output, /Theme import passed/)
})
