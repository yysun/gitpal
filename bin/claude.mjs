import { lstatSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { isAbsolute, join } from 'node:path'

const skill = `---
name: gitpal
description: Open GitPal to review changes and commit history in the current worktree.
disable-model-invocation: true
---

Run the following command in the current project's working directory using the Bash tool with run_in_background set to true.

\`\`\`sh
npx --yes "github:yysun/gitpal#semver:1.x" --open
\`\`\`

Report any immediate launch error. Do not wait for the window to close or perform any Git operations.
`

export function addToClaude() {
  const config = process.env.CLAUDE_CONFIG_DIR || join(homedir(), '.claude')
  if (!isAbsolute(config)) throw Error('CLAUDE_CONFIG_DIR must be an absolute path.')
  const legacy = join(config, 'commands', 'gitpal.md')
  if (lstatSync(legacy, { throwIfNoEntry: false })) {
    throw Error('A /gitpal command already exists at ' + legacy)
  }
  mkdirSync(config, { recursive: true })
  let dir = config
  for (const part of ['skills', 'gitpal']) {
    dir = join(dir, part)
    const stat = lstatSync(dir, { throwIfNoEntry: false })
    if (!stat) mkdirSync(dir)
    else if (!stat.isDirectory()) throw Error('Expected a directory without links at ' + dir)
  }
  const file = join(dir, 'SKILL.md')
  const existing = lstatSync(file, { throwIfNoEntry: false })
  if (existing) {
    if (existing.isFile() && existing.nlink === 1) {
      const previous = readFileSync(file, 'utf8').replaceAll('\r\n', '\n')
      if (previous === skill) return '/gitpal is already installed at ' + file
      if (previous === skill.replace(' --open', '')) {
        writeFileSync(file, skill)
        return 'Updated /gitpal at ' + file
      }
    }
    throw Error('A different /gitpal skill already exists at ' + file)
  }
  writeFileSync(file, skill, { flag: 'wx' })
  return 'Installed /gitpal at ' + file + '. Type /gitpal in a local Claude Code session.'
}
