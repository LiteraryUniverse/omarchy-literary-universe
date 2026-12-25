// Fictional companion API and pictures for previews. Loopback only; prints its origin, logs paths it served.
import { createServer } from 'node:http'
import { readFileSync, appendFileSync } from 'node:fs'
const [log] = process.argv.slice(2)
const read = (name) => readFileSync(new URL(`fixtures/${name}`, import.meta.url))
const ago = (hours) => new Date(Date.now() - hours * 3600000).toISOString()
let fixtures
const server = createServer((req, res) => {
  const path = new URL(req.url, 'http://127.0.0.1').pathname.replace('/api/companion/v1', '')
  if (log) appendFileSync(log, path + '\n')
  if (/^\/pictures\/\w+\.jpg$/.test(path)) return res.setHeader('content-type', 'image/jpeg').end(read(path.slice(1)))
  res.setHeader('content-type', 'application/json')
  if (req.method === 'POST') res.end('{"ok":true}')
  else if (path in fixtures) res.end(JSON.stringify(fixtures[path]))
  else res.writeHead(404).end('{"error":"not_found"}')
})
server.listen(0, '127.0.0.1', () => {
  const origin = `http://127.0.0.1:${server.address().port}`
  fixtures = JSON.parse(read('api.json').toString().replaceAll('{origin}', origin)
    .replace(/\{day:(\d+)\}/g, (_, days) => ago(days * 24).slice(0, 10)).replace(/\{hoursAgo:(\d+)\}/g, (_, hours) => ago(hours)))
  console.log(origin)
})
