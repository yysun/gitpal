// One request per process. Only watch stays alive, bound to the viewer's pipe.
import { watch } from 'node:fs'
import { inspect, detail, discover, watchRoots } from './repo.mjs'

try {
  const request = JSON.parse(Buffer.from(process.argv[2], 'base64').toString())
  if (request.action === 'watch') subscribe(request)
  else if (request.action === 'scan') respond(discover(request.root))
  else if (request.action === 'inspect') {
    const result = inspect(request.root, request.git)
    if (request.path && result.root === request.root) {
      try { result.preview = detail({ ...request, action: 'file' }).text }
      catch (error) { result.preview = error.code === 'ENOENT' ? 'Missing file or folder' : error.message.slice(0, 320) }
    }
    respond(result)
  } else respond(detail(request, request.git))
} catch (error) {
  respond({ error: error.code === 'ENOENT' ? 'Missing file or folder' : error.message.slice(0, 320) })
}

function subscribe({ root, git }) {
  const dirs = watchRoots(root, git)
  const stop = () => process.exit()
  process.stdin.on('end', stop).on('error', stop).resume()
  process.stdout.on('error', stop)
  let timer
  function changed() {
    // Bound the signal rate without starving updates under continuous writes.
    timer ??= setTimeout(() => {
      timer = undefined
      process.stdout.write('!')
    }, 180)
  }
  for (const dir of dirs) {
    try { watch(dir, { recursive: true }, changed).on('error', stop) }
    catch { stop() }
  }
  changed()
}

function respond(value) {
  process.stdout.write(Buffer.from(JSON.stringify(value)).toString('base64'))
}
