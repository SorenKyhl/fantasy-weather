#!/usr/bin/env node
// The steps of scripts/cloud-dev.sh that gcloud has no command for. Each is a Google REST
// call with the access token cloud-dev.sh hands over, so the firebase CLI and its own
// login are never used. Every step is safe to repeat.
//
//   GOOGLE_OAUTH_ACCESS_TOKEN=… node scripts/cloud-rest.mjs <add-firebase|sign-in|rules|ios-app|debug-account|hosting|domain> <project id>
import {createHash, randomBytes} from 'node:crypto'
import {readFileSync, readdirSync, writeFileSync} from 'node:fs'
import {join, relative} from 'node:path'
import {gzipSync} from 'node:zlib'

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

// Registers the iOS app (once) and writes its GoogleService-Info.plist to the given file.
// An app with that bundle id that exists already is used as it is, never made twice.
//   cloud-rest.mjs ios-app <project id> <bundle id> <display name> <output file>
steps['ios-app'] = async () => {
  const [bundleId, displayName, out] = process.argv.slice(4)
  if (!bundleId || !displayName || !out) throw Error('ios-app needs <bundle id> <display name> <output file>')
  const firebase = 'https://firebase.googleapis.com/v1beta1'
  const find = async () => ((await call('GET', `${firebase}/projects/${project}/iosApps?pageSize=100`)).body.apps ?? []).find(a => a.bundleId === bundleId)
  let app = await find()
  if (!app) {
    const op = (await call('POST', `${firebase}/projects/${project}/iosApps`, {bundleId, displayName})).body
    for (let i = 0; i < 30 && !app; i++) {
      const {body} = await call('GET', `${firebase}/${op.name}`)
      if (body.error) throw Error(`iosApps.create failed: ${JSON.stringify(body.error)}`)
      if (body.done) app = await find()
      else await new Promise(r => setTimeout(r, 2000))
    }
    if (!app) throw Error('The iOS app was not there after 60 s. Run this again: it will not make a second one.')
  }
  const config = (await call('GET', `${firebase}/${app.name}/config`)).body
  writeFileSync(out, Buffer.from(config.configFileContents, 'base64'), {mode: 0o600})
  console.error(`iOS app ${app.appId} (${app.bundleId}) → ${out}`)
}

// Makes an email and password account, or takes the one that exists, and marks it as ours
// with the claim that fs-api asks for when PASSWORD_SIGN_IN=our_accounts. A new account
// gets a random password, written to the given file. An account that exists keeps its own.
//   cloud-rest.mjs debug-account <project id> <email> <password file>
steps['debug-account'] = async () => {
  const [email, out] = process.argv.slice(4)
  if (!email || !out) throw Error('debug-account needs <email> <password file>')
  const accounts = `https://identitytoolkit.googleapis.com/v1/projects/${project}/accounts`
  let localId = (await call('POST', `${accounts}:lookup`, {email: [email]})).body.users?.[0]?.localId
  if (!localId) {
    const password = randomBytes(18).toString('base64url')
    localId = (await call('POST', accounts, {email, password})).body.localId
    writeFileSync(out, `email: ${email}\npassword: ${password}\n`, {mode: 0o600, flag: 'wx'})
  }
  // The claim's name is DEBUG_ACCOUNT_CLAIM in src/auth.ts.
  await call('POST', `${accounts}:update`, {localId, customAttributes: JSON.stringify({debug_account: true})})
  console.error(`${email} (${localId}) is marked as ours. It must sign in again to get a token with the mark.`)
}

// Publishes backend/hosting/public to the project's default Firebase Hosting site, with the
// rewrites and headers of backend/hosting/config.json: the invite link host (hosting/README.md).
// The site is made when it is missing. Each run is one new version that replaces the last.
steps.hosting = async () => {
  const api = 'https://firebasehosting.googleapis.com/v1beta1'
  const site = `sites/${project}`
  if ((await call('GET', `${api}/projects/${project}/${site}`, undefined, [404])).status === 404) await call('POST', `${api}/projects/${project}/sites?siteId=${project}`, {})
  const root = here('hosting/public/')
  const files = {}, bodies = {}
  for (const entry of readdirSync(root, {recursive: true, withFileTypes: true})) {
    if (!entry.isFile() || entry.name === '.DS_Store') continue
    const path = join(entry.parentPath, entry.name)
    // Hosting takes each file gzipped, and knows it by the hash of those bytes.
    const zipped = gzipSync(readFileSync(path), {level: 9})
    const hash = createHash('sha256').update(zipped).digest('hex')
    files[`/${relative(root.pathname, path)}`] = hash
    bodies[hash] = zipped
  }
  const version = (await call('POST', `${api}/${site}/versions`, {config: JSON.parse(readFileSync(here('hosting/config.json'), 'utf8'))})).body.name
  const {uploadRequiredHashes = [], uploadUrl} = (await call('POST', `${api}/${version}:populateFiles`, {files})).body
  for (const hash of uploadRequiredHashes) {
    const res = await fetch(`${uploadUrl}/${hash}`, {method: 'POST', signal: AbortSignal.timeout(60000), body: bodies[hash], headers: {authorization: `Bearer ${token}`, 'content-type': 'application/octet-stream'}})
    if (!res.ok) throw Error(`Upload of ${hash} → HTTP ${res.status}: ${await res.text()}`)
  }
  await call('PATCH', `${api}/${version}?update_mask=status`, {status: 'FINALIZED'})
  await call('POST', `${api}/${site}/releases?versionName=${version}`, {})
  console.error(`Released ${Object.keys(files).length} files (${uploadRequiredHashes.length} new) to https://${project}.web.app: ${Object.keys(files).sort().join(' ')}`)
}

// Adds a custom domain to the Hosting site (or reads the one that is there), and prints what
// Firebase says about it: the DNS records it asks for, and the state of the host and the
// certificate. With a second domain name, that one redirects to the first.
//   cloud-rest.mjs domain <project id> <domain> [<domain that redirects to it>]
steps.domain = async () => {
  const [main, redirect] = process.argv.slice(4)
  if (!main) throw Error('domain needs <domain> [<domain that redirects to it>]')
  const domains = `https://firebasehosting.googleapis.com/v1beta1/projects/${project}/sites/${project}/customDomains`
  for (const [name, body] of [[main, {}], ...(redirect ? [[redirect, {redirectTarget: main}]] : [])]) {
    if ((await call('GET', `${domains}/${name}`, undefined, [404])).status === 404) await call('POST', `${domains}?customDomainId=${name}`, body)
    const {body: domain} = await call('GET', `${domains}/${name}`)
    console.log(JSON.stringify({name, hostState: domain.hostState, ownershipState: domain.ownershipState, cert: domain.cert?.state, redirectTarget: domain.redirectTarget, requiredDnsUpdates: domain.requiredDnsUpdates, issues: domain.issues}, null, 1))
  }
}

if (!steps[step]) throw Error(`Unknown step "${step}". One of: ${Object.keys(steps).join(', ')}`)
await steps[step]()
