// Check preview formatting, local file limits and browser isolation.
import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, realpathSync, rmSync, mkdirSync, readFileSync, writeFileSync, symlinkSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { once } from 'node:events'
import { setTimeout as wait } from 'node:timers/promises'
import { preview } from '../bin/preview.mjs'
import { serve } from '../bin/browser.mjs'

test('Markdown tokens become formatting, raw tags stay literal', () => {
  const [result] = preview('doc.Markdown', '# Heading\n\n3. **bold**\n4. *italic*\n\n[img]secret[/img]\n\n![alt](https://example.org/a)\n\n|A|B|\n|-|-|\n|1|2|')
  assert.match(result, /\[font_size=26\]\[b\]Heading/)
  const [quote] = preview('doc.md', '> [link](url) [color=textLink.foreground]')
  assert.match(quote, /^\[color=descriptionForeground\]\[color=textLink\.foreground\]link\[\/color\] \[lb\]color=textLink\.foreground\]/)
  assert.match(result, /3\. \[b\]bold\[\/b\]\n4\. \[i\]italic/)
  assert.match(result, /\[lb\]img\]secret/)
  assert.match(result, /alt/)
  assert.doesNotMatch(result, /https:|\[img\]/)
  assert.match(result, /\[table=2\]/)
  assert.equal(preview('page.html', '<b>X</b>'), undefined)
})

test('local images resolve relative to Markdown without reading links or Git metadata', t => {
  const root = realpathSync.native(mkdtempSync(join(tmpdir(), 'gitpal-images-')))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const png = readFileSync(new URL('../docs/gitpal.png', import.meta.url))
  for (const dir of ['.github', '.git']) {
    mkdirSync(join(root, dir))
    writeFileSync(join(root, dir, 'a b.png'), png)
  }
  symlinkSync(join(root, '.github'), join(root, 'link'), 'junction')
  const parts = preview('docs/readme.md', '**before ![shot](../.github/a%20b.png) after**', root)
  assert.equal(parts[0], '[b]before ')
  assert.equal(parts[2], ' after[/b]')
  assert.deepEqual(Buffer.from(parts[1].data, 'base64'), png)
  for (const path of ['link', '.git', '../outside']) {
    assert.deepEqual(preview('README.md', '![missing](' + path + '/a%20b.png)', root), ['missing'])
  }
})

test('damaged, unsupported and oversized images explain the fallback', t => {
  const root = realpathSync.native(mkdtempSync(join(tmpdir(), 'gitpal-limits-')))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  writeFileSync(join(root, 'bad.png'), 'bad data')
  writeFileSync(join(root, 'huge.png'), Buffer.alloc(8 * 1024 * 1024 + 1))
  assert.match(preview('bad.png', '', root).error, /could not be read/)
  assert.match(preview('huge.png', '', root).error, /8 MiB/)
  assert.match(preview('other.gif', 'Binary file', root).error, /Unsupported/)
  assert.deepEqual(preview('doc.md', '![bad](bad.png) ![big](huge.png) ![gif](other.gif)', root), ['bad big gif'])
})

test('a page request renews the idle timer and inactivity closes the listener', { timeout: 5000 }, async t => {
  const root = realpathSync.native(mkdtempSync(join(tmpdir(), 'gitpal-idle-')))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  writeFileSync(join(root, 'index.html'), 'Hello')
  const { server, stop, url } = await serve(root, 'index.html', 800)
  t.after(() => { if (server.listening) stop() })
  const closed = once(server, 'close')
  await wait(500)
  assert.equal(await (await fetch(url)).text(), 'Hello')
  await wait(450)
  assert.equal(server.listening, true)
  await closed
  assert.equal(server.listening, false)
  await assert.rejects(fetch(url))
})

test('browser Markdown renders on reload and isolates revision snapshots', async t => {
  const root = realpathSync.native(mkdtempSync(join(tmpdir(), 'gitpal-md-')))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  mkdirSync(join(root, 'docs'))
  const name = 'docs/guide #1.Markdown'
  const file = join(root, name)
  writeFileSync(file, '# Guide\n\n**Welcome**\n\n![GitPal](../shot.png)\n\n<script>alert(1)</script>')
  writeFileSync(join(root, 'shot.png'), readFileSync(new URL('../docs/gitpal.png', import.meta.url)))
  writeFileSync(join(root, 'docs', 'code.js'), 'alert(1)')
  const { url, stop } = await serve(root, name)
  t.after(stop)
  const response = await fetch(url)
  assert.match(response.headers.get('content-type'), /text\/html/)
  assert.match(response.headers.get('content-security-policy'), /default-src 'none'/)
  const html = await response.text()
  assert.match(html, /<h1>Guide<\/h1>/)
  assert.match(html, /<strong>Welcome<\/strong>/)
  assert.match(html, /<img src="\.\.\/shot.png"/)
  assert.doesNotMatch(html, /<script>/)
  assert.equal((await fetch(new URL('../shot.png', url))).status, 200)
  assert.equal((await fetch(new URL('code.js', url))).status, 404)
  if (process.env.GITPAL_TEST_CHROME) {
    const { stdout } = await promisify(execFile)(process.env.GITPAL_TEST_CHROME, [
      '--headless', '--no-first-run', '--disable-background-networking', '--user-data-dir=' + join(root, '.profile'),
      '--dump-dom', url
    ], { windowsHide: true, timeout: 20000 })
    assert.match(stdout, /<main><h1>Guide<\/h1>/)
    assert.doesNotMatch(stdout, /<script>/)
  }
  writeFileSync(file, '# Updated')
  assert.match(await (await fetch(url)).text(), /<h1>Updated<\/h1>/)
  const pinned = await serve(root, name, undefined, { text: '# Original' })
  t.after(pinned.stop)
  assert.match(await (await fetch(pinned.url)).text(), /<h1>Original<\/h1>/)
  assert.equal((await fetch(new URL('../shot.png', pinned.url))).status, 404)
})

test('temporary server supports page and shared assets while rejecting unrelated files', async t => {
  const root = realpathSync.native(mkdtempSync(join(tmpdir(), 'gitpal-web-')))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  mkdirSync(join(root, 'docs'))
  mkdirSync(join(root, 'assets'))
  writeFileSync(join(root, 'assets', 'lib.js'), 'window.ready = true')
  writeFileSync(join(root, 'docs', 'data.json'), '{"value":42}')
  writeFileSync(join(root, 'style.css'), 'body { color: blue }')
  writeFileSync(join(root, 'docs', 'a #é.HTML'), '<script src="app.js"></script>')
  writeFileSync(join(root, 'docs', 'app.js'), 'document.title = "Hello"')
  writeFileSync(join(root, 'docs', '.private.js'), 'private')
  writeFileSync(join(root, 'outside.js'), 'private')
  symlinkSync(root, join(root, 'docs', 'link'), 'junction')
  const { url, stop } = await serve(root, 'docs/a #é.HTML')
  t.after(stop)
  assert.match(url, /^http:\/\/127\.0\.0\.1:/)
  assert.match(await (await fetch(url)).text(), /script src/)
  assert.match(await (await fetch(new URL('app.js?v=1', url))).text(), /document.title/)
  assert.match(await (await fetch(new URL('../assets/lib.js', url))).text(), /window.ready/)
  assert.deepEqual(await (await fetch(new URL('data.json', url))).json(), { value: 42 })
  const css = new URL('/style.css', url)
  assert.equal((await fetch(css)).status, 404)
  const headers = { referer: url, 'sec-fetch-site': 'same-origin' }
  assert.match(await (await fetch(css, { headers })).text(), /blue/)
  assert.equal((await fetch(css, { headers: { ...headers, 'sec-fetch-site': 'cross-site' } })).status, 404)
  for (const name of ['../outside.js', '..%2foutside.js', 'link/outside.js', '.private.js', '/app.js']) {
    assert.equal((await fetch(new URL(name, url))).status, 404, name)
  }
  if (process.env.GITPAL_TEST_CHROME) {
    writeFileSync(join(root, 'docs', 'a #é.HTML'), `<link rel="stylesheet" href="/style.css">
      <script src="../assets/lib.js"></script><body><script>
      fetch('data.json').then(r => r.json()).then(data => {
        document.body.textContent = [window.ready, data.value, getComputedStyle(document.body).color].join(' ')
      })
      </script></body>`)
    const { stdout } = await promisify(execFile)(process.env.GITPAL_TEST_CHROME, [
      '--headless', '--no-first-run', '--disable-background-networking', '--user-data-dir=' + join(root, '.profile'),
      '--virtual-time-budget=3000', '--dump-dom', url
    ], { windowsHide: true, timeout: 20000 })
    assert.match(stdout, /true 42 rgb\(0, 0, 255\)/)
  }
})
