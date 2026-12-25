import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createServer } from 'node:http'
import { spawn } from 'node:child_process'
import { mkdtemp, writeFile, mkdir, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { run } from '../src/bridge.mjs'

test('bridge preserves ambiguous captures and isolates drafts when accounts change', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'lu-bridge-'))
  const oldPath = process.env.PATH, oldState = process.env.XDG_STATE_HOME
  let userId = 'alice', failCapture = true
  const captures = []
  const server = createServer(async (req, res) => {
    let body = ''; for await (const chunk of req) body += chunk
    res.setHeader('content-type', 'application/json')
    assert.equal(req.headers.authorization, 'Bearer test-token')
    if(req.url.endsWith('/summary')) res.end(JSON.stringify({userId,diary:{due:false}}))
    else if(req.url.endsWith('/capture')) { captures.push(JSON.parse(body)); if(failCapture){failCapture=false;res.writeHead(503).end('{"error":"unavailable"}')}else res.end('{"ok":true}') }
    else if(req.url.endsWith('/scratchpad')) res.end(JSON.stringify({text:'Existing\n\nSecond\n\n\n\nAfter a gap\n\n'}))
    else if(req.url.endsWith('/notifications')) res.end('{"available":true,"items":[],"hasMore":false}')
    else if(req.url.endsWith('/tasks')) res.end('{"items":[]}')
    else if(req.url.endsWith('/article')) res.end('null')
    else res.writeHead(404).end('{}')
  })
  try {
    await mkdir(join(dir,'bin'))
    await writeFile(join(dir,'bin/secret-tool'), '#!/bin/sh\nprintf \'%s\' \'{"accessToken":"test-token","refreshToken":"test-refresh","clientId":"test-client","expiresAt":4102444800000}\'\n', {mode:0o700})
    process.env.PATH = `${dir}/bin:${oldPath}`; process.env.XDG_STATE_HOME = dir
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
    const base=`http://127.0.0.1:${server.address().port}`
    // Paragraph breaks become single lines; an empty paragraph stays one blank line.
    assert.equal((await run({action:'refresh'},base)).scratchpad.text,'Existing\nSecond\n\nAfter a gap')
    await run({action:'draft',userId:'alice',text:'Keep this note'},base)
    userId='bob'
    assert.equal((await run({action:'refresh'},base)).draft,'')
    await assert.rejects(run({action:'capture',userId:'alice',text:'Keep this note'},base),/account_changed/)
    // A panel that still shows alice keeps her note, and bob never sees it.
    await run({action:'draft',userId:'alice',text:'Keep this longer note'},base)
    assert.equal((await run({action:'refresh'},base)).draft,'')
    userId='alice'
    assert.equal((await run({action:'refresh'},base)).draft,'Keep this longer note')
    const uncertain=await run({action:'capture',userId:'alice',text:'Keep this note'},base)
    assert.equal(uncertain.pending,true)
    const retried=await run({action:'capture',userId:'alice',text:'Do not replace the pending operation'},base)
    // The pending note goes out unchanged, and the one typed meanwhile stays as the draft.
    assert.equal(retried.draft,'Do not replace the pending operation')
    assert.equal(retried.pending,false)
    assert.deepEqual(captures[0],captures[1])
    assert.equal(captures[1].text,'Keep this note')
    // A panel that still shows an older version sends what another monitor stored, and nothing once that was sent.
    await run({action:'draft',userId:'alice',text:'Old and longer'},base)
    assert.equal((await run({action:'capture',userId:'alice',text:'Old',unsaved:false},base)).draft,'')
    assert.equal(captures[2].text,'Old and longer')
    await run({action:'capture',userId:'alice',text:'Old',unsaved:false},base)
    assert.equal(captures.length,3)
    await assert.rejects(run({action:'capture',userId:'alice',text:' ',unsaved:true},base),/input/)
    // A note that could not be sent is stored, and the panel learns that. Once another monitor sent it, a retry sends
    // nothing: not that note again, and not the draft written since.
    failCapture=true
    assert.equal((await run({action:'capture',userId:'alice',text:'First ',unsaved:true},base)).draft,'First')
    assert.equal((await run({action:'capture',userId:'alice',text:'Second',unsaved:true},base)).draft,'Second')
    assert.equal(captures.length,5)
    assert.equal((await run({action:'capture',userId:'alice',text:'First ',unsaved:false,retry:true},base)).draft,'Second')
    assert.equal(captures.length,5)
    // JSON escaping must not reject otherwise valid 20,000-character drafts.
    const output = await new Promise((resolve, reject) => {
      const child = spawn(process.execPath, [new URL('../src/bridge.mjs', import.meta.url).pathname], {
        env: { ...process.env, LU_COMPANION_URL: base }, stdio: ['pipe', 'pipe', 'pipe']
      })
      let stdout = ''
      child.stdout.on('data', chunk => stdout += chunk)
      child.on('error', reject)
      child.on('exit', code => code === 0 ? resolve(JSON.parse(stdout)) : reject(new Error(stdout)))
      child.stdin.end(JSON.stringify({ action: 'draft', userId: 'alice', text: '"'.repeat(20000) }) + '\n')
    })
    assert.equal(output.draftSaved, true)
    assert.equal((await run({action:'refresh'},base)).draft.length, 20000)
  } finally {
    process.env.PATH=oldPath
    if(oldState===undefined)delete process.env.XDG_STATE_HOME;else process.env.XDG_STATE_HOME=oldState
    server.closeAllConnections(); await new Promise(resolve=>server.close(resolve)); await rm(dir,{recursive:true,force:true})
  }
})
