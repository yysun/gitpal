// One short-lived read per request. Watch notifications stay in the native helper.
import { inspect, detail, discover } from './repo.mjs'

try {
  const request = JSON.parse(Buffer.from(process.argv[2], 'base64').toString())

  if (request.action === 'scan') respond(discover(request.root))
  else if (request.action === 'inspect' || request.action === 'refresh') {
    const result = inspect(request.root, request.git, request.action === 'inspect')
    if (request.path && result.root === request.root) {
      try { result.preview = detail({ ...request, action: request.kind }, request.git).text }
      catch (error) { result.preview = error.code === 'ENOENT' ? 'Missing file or folder' : error.message.slice(0, 320) }
    }
    respond(result)
  } else respond(detail(request, request.git))
} catch (error) {
  respond({ error: error.code === 'ENOENT' ? 'Missing file or folder' : error.message.slice(0, 320) })
}

function respond(value) {
  process.stdout.write(Buffer.from(JSON.stringify(value)).toString('base64'))
}
