import { spawn } from 'node:child_process'
import { chmod, mkdir, readFile, readdir, writeFile, rename, open, rm, stat, utimes } from 'node:fs/promises'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { createHash, randomUUID } from 'node:crypto'
import { pathToFileURL } from 'node:url'
import { ApiError } from './http.mjs'
export const stateDirectory = (base) => join(process.env.XDG_STATE_HOME || join(homedir(), '.local/state'), 'literary-universe-omarchy', createHash('sha256').update(base).digest('hex'))
export async function readState(dir) {
  try { return JSON.parse(await readFile(join(dir, 'state.json'), 'utf8')) } catch (error) { if (error.code === 'ENOENT') return {}; throw new ApiError('local_storage') }
}
async function privateDirectory(dir) {
  await mkdir(dir, { recursive: true, mode: 0o700 })
  await chmod(dir, 0o700)
}
async function writePrivate(dir, name, data) {
  await privateDirectory(dir)
  const temp = join(dir, `.${name}.${randomUUID()}.tmp`)
  await writeFile(temp, data, { mode: 0o600, flag: 'wx' })
  await rename(temp, join(dir, name))
}
export const writeState = (dir, state) => writePrivate(dir, 'state.json', JSON.stringify(state))
/**
 * Downloads each picture once and maps its URL to a local file URL for Qt, or '' if it failed.
 * Files nobody asked for in a day are deleted: the panel on another monitor may still show the others.
 */
export async function cachedPictures(dir, urls, download) {
  const name = (url) => `cover-${createHash('sha256').update(url).digest('hex').slice(0, 32)}`
  const files = await Promise.all(urls.map(async (url) => {
    try {
      const file = join(dir, name(url))
      const now = new Date()
      await utimes(file, now, now).catch(async () => writePrivate(dir, name(url), await download(url)))
      return pathToFileURL(file).href
    } catch { return '' }
  }))
  for (const entry of await readdir(dir).catch(() => [])) {
    if (!entry.startsWith('cover-')) continue
    const used = await stat(join(dir, entry)).catch(() => null)
    if (used && used.mtimeMs < Date.now() - 86400000) await rm(join(dir, entry), { force: true })
  }
  return Object.fromEntries(urls.map((url, index) => [url, files[index]]))
}
/** Serializes refresh-token rotation and local edits across monitors/processes. */
export async function withLock(dir, run) {
  await privateDirectory(dir)
  const lock = await open(join(dir, 'lock'), 'a', 0o600)
  try {
    await new Promise((resolve, reject) => {
      const child = spawn('flock', ['-n', '3'], { stdio: ['ignore', 'ignore', 'ignore', lock.fd] })
      child.on('error', () => reject(new ApiError('local_storage')))
      child.on('exit', (code) => code === 0 ? resolve() : reject(new ApiError('busy')))
    })
    return await run()
  } finally { await lock.close() }
}
export function plainMarkup(value) {
  return String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').slice(0, 1000)
}
export function pendingNotifications(previous, items, now = Date.now()) {
  if (!previous?.checkedAt) return []
  const seen = new Set(previous.ids || [])
  return items.filter((n) => !n.read && !seen.has(n.id) && Date.parse(n.createdAt) >= Math.max(previous.checkedAt, now - 300000))
}
