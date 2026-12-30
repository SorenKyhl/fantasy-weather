#!/usr/bin/env node
// The steps of scripts/cloud-dev.sh that gcloud has no command for. Each is a Google REST
// call with the access token cloud-dev.sh hands over, so the firebase CLI and its own
// login are never used. Every step is safe to repeat.
//
//   GOOGLE_OAUTH_ACCESS_TOKEN=… node scripts/cloud-rest.mjs <add-firebase|sign-in|rules> <project id>
import {readFileSync} from 'node:fs'

const [step, project] = process.argv.slice(2)
const token = process.env.GOOGLE_OAUTH_ACCESS_TOKEN
if (!project || !token) throw Error('Usage: GOOGLE_OAUTH_ACCESS_TOKEN=… cloud-rest.mjs <add-firebase|sign-in|rules> <project id>')
const here = name => new URL(`../${name}`, import.meta.url)

// Returns the JSON answer. Any status that is not 2xx and not in `allow` stops the script.
async function call(method, url, body, allow = []) {
  const res = await fetch(url, {
    method, signal: AbortSignal.timeout(60000), body: body && JSON.stringify(body),
    headers: {authorization: `Bearer ${token}`, 'x-goog-user-project': project, 'content-type': 'application/json'},
  })
  const text = await res.text()
  if (!res.ok && !allow.includes(res.status)) throw Error(`${method} ${url} → HTTP ${res.status}: ${text}`)
  console.error(`${method} ${url} → ${res.status}`)
  return {status: res.status, body: text ? JSON.parse(text) : {}}
}

const steps = {
  // Makes the GCP project a Firebase project. 409 = it is one already.
  async 'add-firebase'() {
    const firebase = 'https://firebase.googleapis.com/v1beta1'
    if ((await call('GET', `${firebase}/projects/${project}`, undefined, [403, 404])).status === 200) return
    const op = (await call('POST', `${firebase}/projects/${project}:addFirebase`, {}, [409])).body
    for (let i = 0; op.name && i < 30; i++) {
      const {body} = await call('GET', `${firebase}/${op.name}`)
      if (body.error) throw Error(`addFirebase failed: ${JSON.stringify(body.error)}`)
      if (body.done) return
      await new Promise(r => setTimeout(r, 2000))
    }
    if (op.name) throw Error('addFirebase did not finish in 60 s. Run setup again.')
  },

  // Turns sign-in on, with the anonymous and the email/password providers. Google sign-in
  // needs an OAuth client that only the Firebase console makes: docs/deploy.md, "After setup".
  async 'sign-in'() {
    const idp = 'https://identitytoolkit.googleapis.com'
    const config = `${idp}/admin/v2/projects/${project}/config`
    if ((await call('GET', config, undefined, [404])).status === 404) await call('POST', `${idp}/v2/projects/${project}/identityPlatform:initializeAuth`, {}, [409])
    await call('PATCH', `${config}?updateMask=signIn.anonymous.enabled,signIn.email.enabled,signIn.email.passwordRequired`,
      {signIn: {anonymous: {enabled: true}, email: {enabled: true, passwordRequired: true}}})
  },

  // Publishes firestore.rules, and the single-field indexes of firestore.indexes.json.
  async rules() {
    const rules = `https://firebaserules.googleapis.com/v1/projects/${project}`
    const content = readFileSync(here('firestore.rules'), 'utf8')
    const ruleset = (await call('POST', `${rules}/rulesets`, {source: {files: [{name: 'firestore.rules', content}]}})).body.name
    const release = {name: `projects/${project}/releases/cloud.firestore`, rulesetName: ruleset}
    if ((await call('POST', `${rules}/releases`, release, [409])).status === 409) await call('PATCH', `${rules}/releases/cloud.firestore`, {release})

    const {indexes, fieldOverrides} = JSON.parse(readFileSync(here('firestore.indexes.json'), 'utf8'))
    if (indexes.length) throw Error('firestore.indexes.json has a composite index. This script publishes single-field indexes only: add the call.')
    for (const f of fieldOverrides) {
      const field = `https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/collectionGroups/${f.collectionGroup}/fields/${f.fieldPath}`
      await call('PATCH', `${field}?updateMask=indexConfig`, {
        indexConfig: {indexes: f.indexes.map(i => ({queryScope: i.queryScope, fields: [{fieldPath: f.fieldPath, order: i.order}]}))},
      })
    }
  },
}

if (!steps[step]) throw Error(`Unknown step "${step}". One of: ${Object.keys(steps).join(', ')}`)
await steps[step]()
