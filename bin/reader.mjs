// One request per process. Base64 keeps paths and text independent of console encoding.
import { inspect, detail, discover } from './repo.mjs'

try {
  const request = JSON.parse(Buffer.from(process.argv[2], 'base64').toString())
  const result = request.action === 'scan' ? discover(request.root)
    : request.action === 'inspect' ? inspect(request.root, request.git) : detail(request, request.git)
  respond(result)
} catch (error) {
  respond({ error: error.code === 'ENOENT' ? 'Missing file or folder' : error.message.slice(0, 320) })
}

function respond(value) {
  process.stdout.write(Buffer.from(JSON.stringify(value)).toString('base64'))
}
