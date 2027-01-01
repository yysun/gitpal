// Emit escaped Markdown markup and image data. GitPal resolves color roles at draw time.
import { createRequire } from 'node:module'
import { readFileSync, statSync } from 'node:fs'
import { posix } from 'node:path'
import { resolveFile } from './browser.mjs'

// The reader handles one request. Load the parser only for Markdown.
const require = createRequire(import.meta.url)
const literal = text => text.replaceAll('[', '[lb]')
const styles = {
  strong: 'b', em: 'i', s: 's', link: 'color=textLink.foreground', blockquote: 'color=descriptionForeground',
  th: 'cell', td: 'cell'
}

const image = /\.(png|jpe?g|webp)$/i

// Limit the whole document, including repeated images, before sending bytes to Godot.
function pictures(root) {
  let bytes = 8 * 1024 * 1024, pixels = 16_000_000, attempts = 64
  return (path, standalone = false) => {
    const problem = message => standalone ? { error: message } : undefined
    if (!root || !image.test(path) || --attempts < 0) return
    try {
      const file = resolveFile(root, path.split('/'), true)
      if (statSync(file).size > bytes) return problem('Image exceeds the 8 MiB preview limit.')
      const data = readFileSync(file)
      bytes -= data.length
      const { type, width, height } = require('image-size').imageSize(data)
      if (!['png', 'jpg', 'webp'].includes(type) || !width || !height) return problem('Unsupported image format. Choose a PNG, JPEG or WebP file.')
      if (width > 8192 || height > 8192 || width * height > pixels) return problem('Image exceeds 16 megapixels or 8192 pixels on one side.')
      pixels -= width * height
      return { type, data: data.toString('base64') }
    } catch {
      return problem('Image could not be read. It may be damaged, missing or a symbolic link.')
    }
  }
}

// Only the renderer emits BBCode. Images are separate from repository text.
export function preview(path, text, root) {
  const picture = pictures(root)
  if (image.test(path)) return picture(path, true)
  if (root && /\.(gif|bmp|tiff?|ico|avif|heic)$/i.test(path) && /^(Binary file|File exceeds)/.test(text)) {
    return { error: 'Unsupported image format. Choose a PNG, JPEG or WebP file.' }
  }
  if (!/\.(md|markdown)$/i.test(path)) return
  try {
    const md = new (require('markdown-it'))()
    const tokens = md.parse(text, {})
    const lists = []
    const out = []
    const parts = []
    function render(token, index) {
      const { type, content, tag, hidden } = token
      const style = styles[type.split('_')[0]]
      if (style) {
        if (token.nesting === 1) out.push('[' + style + ']')
        else out.push('[/' + style.split('=')[0] + ']')
        return
      }
      switch (type) {
        case 'inline': token.children.forEach(render); break
        case 'text': case 'text_special': out.push(literal(content)); break
        case 'image': {
          const src = token.attrGet('src').split(/[?#]/)[0]
          let img
          try {
            const name = decodeURIComponent(src)
            if (!/^(\/|[a-z]+:)/i.test(name)) img = picture(posix.join(posix.dirname(path), name))
          } catch { /* Malformed URL */ }
          const alt = content || 'Image unavailable'
          if (img) parts.push(out.splice(0).join(''), { ...img, alt })
          else out.push(literal(alt))
          break
        }
        case 'heading_open': out.push('[font_size=' + [26, 22, 19, 17, 16, 15][tag[1] - 1] + '][b]'); break
        case 'heading_close': out.push('[/b][/font_size]\n\n'); break
        case 'paragraph_close': out.push(hidden ? '\n' : '\n\n'); break
        case 'softbreak': out.push(' '); break
        case 'hardbreak': out.push('\n'); break
        case 'hr': out.push('────────────\n\n'); break
        case 'code_inline': out.push('[code]' + literal(content) + '[/code]'); break
        case 'code_block': case 'fence': out.push('[code]' + literal(content) + '[/code]\n'); break
        case 'bullet_list_open': lists.push(null); break
        case 'ordered_list_open': lists.push(Number(token.attrGet('start') ?? 1)); break
        case 'list_item_open':
          out.push('    '.repeat(lists.length - 1), lists.at(-1) === null ? '• ' : lists[lists.length - 1]++ + '. ')
          break
        case 'bullet_list_close': case 'ordered_list_close':
          if (lists.length === 1) out.push('\n')
          lists.pop()
          break
        case 'table_open': {
          let cols = 0
          for (let i = index + 1; tokens[i].type !== 'tr_close'; i++) {
            if (tokens[i].type === 'th_open') cols++
          }
          out.push('[table=' + cols + ']')
          break
        }
        case 'table_close': out.push('[/table]\n\n'); break
      }
    }
    tokens.forEach(render)
    parts.push(out.join('').trimEnd())
    return parts
  } catch {
    return undefined // A parser failure must not prevent reading the source.
  }
}
