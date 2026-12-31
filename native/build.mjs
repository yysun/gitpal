// Maintainer-only cross-build. Never invoke a compiler during npm installation.
import { execFileSync } from 'node:child_process'
import { chmodSync } from 'node:fs'

for (const [target, name] of [
  ['x86_64-windows-gnu', 'win32-x64.exe'],
  ['x86_64-macos.11.0', 'darwin-x64'],
  ['aarch64-macos.11.0', 'darwin-arm64']
]) {
  const output = 'bin/watch-' + name
  const args = name.endsWith('.exe') ? ['-municode'] : ['native/CoreServices.tbd', 'native/CoreFoundation.tbd']
  execFileSync(process.env.ZIG || 'zig', ['cc', '-target', target, '-Os', '-s', '-Wall', '-Werror',
    'native/watch.c', ...args, '-o', output], { stdio: 'inherit' })
  chmodSync(output, 0o755)
}
