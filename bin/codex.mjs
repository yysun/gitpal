import { lstatSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { basename, join } from 'node:path'
import { isDeepStrictEqual } from 'node:util'
import { parse, stringify } from 'smol-toml'

// Follow the newest 1.x release, not whatever is on the default branch.
const command = 'npx --yes "github:yysun/gitpal#semver:1.x" --open'

export function addToCodex(root) {
  let dir = root
  for (const part of ['.codex', 'environments']) {
    dir = join(dir, part)
    const stat = lstatSync(dir, { throwIfNoEntry: false })
    if (!stat) mkdirSync(dir)
    else if (!stat.isDirectory()) throw Error('Expected a directory without links at ' + dir)
  }

  const file = join(dir, 'environment.toml')
  const stat = lstatSync(file, { throwIfNoEntry: false })
  if (stat && (!stat.isFile() || stat.nlink !== 1)) throw Error('Expected an unlinked regular file at ' + file)
  const original = stat ? readFileSync(file, 'utf8') : ''
  const header = original.trim() ? '' : stringify({ version: 1, name: basename(root), setup: { script: '' } })
  const source = original.replace(/^\uFEFF/, '')
  const config = parse(source)
  const { actions = [] } = config
  if (!Array.isArray(actions)) throw Error('Expected an actions list in ' + file)
  for (const action of actions) {
    if (action.name?.toLowerCase() !== 'gitpal') continue
    const launches = [command, 'npx --yes "github:yysun/gitpal" --open', 'npx "github:yysun/gitpal" --open']
    if (launches.includes(action.command)) return 'GitPal is already configured in ' + file
    // Upgrade only a recognized command, preserving comments and other actions.
    const next = action.command + ' --open'
    if (launches.includes(next)) {
      const old = action.command
      action.command = next
      for (const quote of [value => "'" + value + "'", JSON.stringify]) {
        const updated = original.replace(quote(old), quote(next))
        if (!isDeepStrictEqual(parse(updated.replace(/^\uFEFF/, '')), config)) continue
        writeFileSync(file, updated)
        return 'Updated Run → GitPal in ' + file
      }
    }
    throw Error('An action named GitPal already has a different command in ' + file)
  }

  // Append only, keeping comments, setup scripts and formatting intact.
  const block = stringify({ actions: [{ name: 'GitPal', icon: 'run', command }] })
  const eol = original.includes('\r\n') ? '\r\n' : '\n'
  const prefix = header ? header.trimEnd() + '\n\n' : original.endsWith('\n') ? '\n' : '\n\n'
  const addition = (prefix + block.trimEnd() + '\n').replace(/\n/g, eol)
  // Inline arrays, for example, cannot be extended with [[actions]].
  parse(source + addition)
  writeFileSync(file, addition, { flag: stat ? 'a' : 'wx' })
  return 'Added Run → GitPal to ' + file
}
