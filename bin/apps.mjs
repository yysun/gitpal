// Add GitPal to ~/Applications or the Start menu without replacing unrelated items.
// Both are per user, so setup never needs administrator rights.
import { execFileSync } from 'node:child_process'
import { constants, copyFileSync, lstatSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { dirname, join } from 'node:path'
import { findGit } from './repo.mjs'

function exists(path) {
  return lstatSync(path, { throwIfNoEntry: false })
}

function conflict(path) {
  throw Error('A different item already exists at ' + path)
}

// Use the Windows known folder so redirected Start menus work.
// Pass paths as data, never as PowerShell source.
function windowsShortcut(apps, folder) {
  const npx = join(dirname(process.execPath), 'node_modules', 'npm', 'bin', 'npx-cli.js')
  if (!exists(npx)) throw Error('Cannot find npx alongside Node.js at ' + npx)
  const icon = join(folder, 'gitpal.ico')
  const asset = new URL('./gitpal.ico', import.meta.url)
  if (!exists(icon)) copyFileSync(asset, icon, constants.COPYFILE_EXCL)
  else if (!exists(icon).isFile() || !readFileSync(icon).equals(readFileSync(asset))) conflict(icon)

  const script = `
    $ErrorActionPreference = 'Stop'
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $apps = $env:GITPAL_APPS
    if (!$apps) { $apps = [Environment]::GetFolderPath('Programs') }
    if (!$apps) { throw 'Cannot find the Start menu folder.' }
    $file = Join-Path $apps 'GitPal.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($file)
    if (Test-Path -LiteralPath $file) {
      if ($link.TargetPath -ne $env:GITPAL_NODE -or
          $link.WorkingDirectory -ne $env:GITPAL_FOLDER -or
          $link.Arguments -cne $env:GITPAL_ARGS) { throw "A different item already exists at $file" }
      "Already installed at $file"
    } else {
      $link.TargetPath = $env:GITPAL_NODE
      $link.Arguments = $env:GITPAL_ARGS
      $link.WorkingDirectory = $env:GITPAL_FOLDER
      $link.Description = 'Open GitPal'
      $link.IconLocation = $env:GITPAL_ICON + ',0'
      $link.WindowStyle = 7
      $link.Save()
      "Created $file"
    }
  `
  const powershell = join(process.env.SystemRoot, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe')
  try {
    return execFileSync(powershell, ['-NoProfile', '-NonInteractive', '-Command', script], {
      windowsHide: true, encoding: 'utf8', stdio: 'pipe', timeout: 30000,
      env: { ...process.env, GITPAL_APPS: apps ?? '', GITPAL_NODE: process.execPath,
        GITPAL_ARGS: '"' + npx + '" --yes "github:yysun/gitpal#semver:1.x" --open', GITPAL_FOLDER: folder, GITPAL_ICON: icon }
    }).trim()
  } catch (error) {
    // Keep the embedded PowerShell script out of the viewer's error dialog.
    throw Error(error.stderr?.trim().split(/\r?\n/)[0] || 'Could not create the Start menu shortcut.')
  }
}

const plist = `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.yysun.gitpal.launcher</string>
<key>CFBundleName</key><string>GitPal</string>
<key>CFBundleExecutable</key><string>GitPal</string>
<key>CFBundleIconFile</key><string>gitpal.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
`

function quote(value) {
  return "'" + value.replaceAll("'", "'\\''") + "'"
}

export function macShortcut(apps, folder, nodeDir, gitDir) {
  const app = join(apps, 'GitPal.app')
  const contents = join(app, 'Contents')
  const executable = join(contents, 'MacOS', 'GitPal')
  // Finder doesn't inherit the user's interactive shell PATH.
  const script = `#!/bin/sh
export PATH=${quote(nodeDir + ':' + gitDir)}:"$PATH"
cd ${quote(folder)} || exit 1
exec npx --yes "github:yysun/gitpal#semver:1.x" --open
`
  if (exists(app)) {
    if (![app, contents, join(contents, 'MacOS')].every(dir => exists(dir)?.isDirectory()) ||
        !exists(executable)?.isFile() || exists(executable).nlink !== 1) conflict(app)
    if (readFileSync(executable, 'utf8') !== script) conflict(app)
    return 'Already installed at ' + app
  }
  // A new Mac account has no ~/Applications.
  mkdirSync(apps, { recursive: true })
  mkdirSync(app)
  mkdirSync(join(contents, 'MacOS'), { recursive: true })
  mkdirSync(join(contents, 'Resources'))
  copyFileSync(new URL('./gitpal.icns', import.meta.url), join(contents, 'Resources', 'gitpal.icns'))
  writeFileSync(join(contents, 'Info.plist'), plist)
  writeFileSync(executable, script, { mode: 0o755 })
  return 'Created ' + app
}

// The new shortcut is out of sight, so say where to find it.
function withHint(message, hint) {
  return message.startsWith('Created') ? message + '\n' + hint : message
}

export function addToApps({ apps, base } = {}) {
  const windows = process.platform === 'win32'
  const data = base ?? (windows ? process.env.LOCALAPPDATA : join(homedir(), 'Library', 'Application Support'))
  if (!data) throw Error('Restore LOCALAPPDATA and retry.')
  // Earlier desktop shortcuts also start in this folder, so keep its name.
  const folder = join(data, 'GitPal', 'Desktop')
  mkdirSync(folder, { recursive: true })
  if (windows) return withHint(windowsShortcut(apps, folder), 'Next time, press Start and type GitPal.')
  const nodeDir = dirname(process.execPath)
  if (!exists(join(nodeDir, 'npx'))) throw Error('Cannot find npx alongside Node.js in ' + nodeDir)
  return withHint(macShortcut(apps ?? join(homedir(), 'Applications'), folder, nodeDir, dirname(findGit())),
    'Next time, open GitPal from Spotlight or the Applications folder in your home folder.')
}
