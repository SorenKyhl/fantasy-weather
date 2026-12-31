#!/usr/bin/env node
// Internal TestFlight only. See docs/internal-release.md. A release always
// names the approved build explicitly. --status and --verify never upload.
import {createHash, createPrivateKey, sign} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync,
        rmSync, writeFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {setTimeout as delay} from 'node:timers/promises';

const script = fileURLToPath(import.meta.url);
const app = resolve(dirname(script), '..');
const bundle = 'com.mcmackmedia.fantasysnowfall';
const branch = 'michael/feature/flutter-globe';
const team = '7JTEG44RSW';
const version = '0.1.0';
const common = {destination: 'export', manageAppVersionAndBuildNumber: false,
  signingStyle: 'automatic', teamID: team, uploadSymbols: false};
const distribution = {...common, method: 'app-store-connect', testFlightInternalTestingOnly: true};
const thinning = {...common, method: 'debugging', thinning: 'iPhone16,1',
  generateAppStoreInformation: false, stripSwiftSymbols: true};
const read = path => readFileSync(path, 'utf8').trim();
const sha = path => createHash('sha256').update(readFileSync(path)).digest('hex');
const save = (path, data) => writeFileSync(path, data, {flag: 'wx', mode: 0o600});
const secrets = process.env.SECRETS_DIR && resolve(process.env.SECRETS_DIR);
const flutter = process.env.FLUTTER || join(homedir(), 'fvm/versions/3.50.4/bin/flutter');
const sensitive = new Set();
function need(ok, why) {
  if (!ok) throw new Error(why);
}

// Never stringify a child-process exception: the argv includes credentials.
function run(cmd, args, cwd = app, input) {
  const r = spawnSync(cmd, args, {cwd, input, encoding: 'utf8', maxBuffer: 128 * 1024 * 1024});
  if (r.status !== 0) {
    let reason = [r.stderr, r.stdout].join('\n').split('\n')
      .filter(s => /error:|^error |^Release check failed:|^fatal:/i.test(s)).slice(-3).join('\n');
    for (const v of sensitive) reason = reason.replaceAll(v, '[redacted]');
    throw new Error(`${cmd} failed (${r.status ?? r.error?.code ?? r.signal}) ${reason}`);
  }
  return r.stdout.trim();
}
const plist = p => JSON.parse(run('plutil', ['-convert', 'json', '-o', '-', p]));
const git = (...args) => run('git', args);
function oneIpa(dir) {
  const files = readdirSync(dir).filter(f => f.endsWith('.ipa'));
  need(files.length === 1, 'Expected a single IPA');
  return join(dir, files[0]);
}

function credentials() {
  const {ASC_UPLOAD_KEY_ID: kid, ASC_ISSUER_ID: issuer} = process.env;
  delete process.env.ASC_UPLOAD_KEY_ID;
  delete process.env.ASC_ISSUER_ID;
  need(/^[A-Z0-9]{10}$/.test(kid) && /^[a-f0-9-]{36}$/i.test(issuer), 'Check ASC_ENV_FILE');
  const key = join(homedir(), '.appstoreconnect/private_keys', `AuthKey_${kid}.p8`);
  sensitive.add(kid);
  sensitive.add(issuer);
  need(existsSync(key), 'Missing App Store Connect private key');
  return {kid, issuer, key,
    signing: ['-allowProvisioningUpdates', '-authenticationKeyPath', key,
      '-authenticationKeyID', kid, '-authenticationKeyIssuerID', issuer]};
}

// GET only. Read buildUploads too: a local cloud-signed export can reserve
// a number before a build appears in /builds. Never create a group or tester.
async function status({kid, issuer, key}, build) {
  const now = Math.floor(Date.now() / 1000);
  const enc = o => Buffer.from(JSON.stringify(o)).toString('base64url');
  const jwt = enc({alg: 'ES256', kid, typ: 'JWT'}) + '.' +
    enc({iss: issuer, iat: now - 10, exp: now + 240, aud: 'appstoreconnect-v1'});
  const token = jwt + '.' + sign('sha256', Buffer.from(jwt), {
    key: createPrivateKey(readFileSync(key)), dsaEncoding: 'ieee-p1363',
  }).toString('base64url');
  async function get(route, params = {}) {
    const url = new URL('https://api.appstoreconnect.apple.com/v1/' + route);
    url.search = new URLSearchParams(params);
    const response = await fetch(url, {redirect: 'error', signal: AbortSignal.timeout(30000),
      headers: {Authorization: 'Bearer ' + token, 'User-Agent': 'ReleaseClient/1.0'}});
    need(response.ok, `App Store Connect GET failed (${response.status})`);
    const result = await response.json();
    need(!result.links?.next, 'Incomplete App Store Connect page. Inspect before continuing.');
    return result.data;
  }
  const apps = await get('apps', {'filter[bundleId]': bundle, limit: 2});
  const a = apps[0]?.attributes;
  need(apps.length === 1 && a.bundleId === bundle && a.sku === 'fantasysnowfall' &&
    a.name === 'Fantasy Snowfall', 'Unexpected app record');
  const id = apps[0].id;
  const [builds, uploads, groups] = await Promise.all([
    get('builds', {'filter[app]': id, limit: 200}),
    get(`apps/${id}/buildUploads`, {limit: 200}), get(`apps/${id}/betaGroups`, {limit: 200}),
  ]);
  need(groups.length === 1 && groups[0].attributes.isInternalGroup &&
    groups[0].attributes.hasAccessToAllBuilds, 'Review TestFlight audience');
  const group = `betaGroups/${groups[0].id}`;
  const [members, assigned] = await Promise.all([
    get(group + '/betaTesters', {'fields[betaTesters]': 'firstName,lastName', limit: 2}),
    get(group + '/builds', {limit: 200}),
  ]);
  need(members.length === 1, 'Expected a single internal tester');
  const member = members[0].attributes;
  if (process.env.TESTFLIGHT_TESTER) {
    need([member.firstName, member.lastName].map(s => s?.trim()).join(' ').toLowerCase() ===
      process.env.TESTFLIGHT_TESTER.trim().toLowerCase(),
      'Unexpected internal tester');
  }
  const numbers = [...builds.map(b => b.attributes.version), ...uploads.map(u => u.attributes.cfBundleVersion)];
  need(numbers.every(n => /^\d+$/.test(n)), 'Review build numbering');
  const found = builds.find(b => b.attributes.version === build);
  const receipt = uploads.find(u => u.attributes.cfBundleVersion === build)?.attributes;
  const state = found?.attributes.processingState;
  const stage = receipt?.state?.state ?? receipt?.state;
  const listed = !!found && assigned.some(b => b.id === found.id);
  const next = Math.max(0, ...numbers.map(Number)) + 1;
  console.log({build, next, stage, state, listed, testers: members.length});
  need(!receipt?.state?.errors?.length && !['FAILED', 'INVALID'].includes(state) &&
       stage !== 'FAILED', 'Apple reported a build error');
  if (receipt?.state?.warnings?.length) console.warn('Review Apple processing warnings');
  let ready = false;
  if (state === 'VALID') {
    const [v, beta] = await Promise.all(['preReleaseVersion', 'buildBetaDetail']
      .map(part => get(`builds/${found.id}/${part}`)));
    const b = found.attributes;
    need(v.attributes.version === version && v.attributes.platform === 'IOS' &&
      (b.buildAudienceType ?? b.audienceType) === 'INTERNAL_ONLY' && !b.expired &&
      b.usesNonExemptEncryption === false && beta.attributes.externalBuildState === 'NOT_APPLICABLE',
      'Review version, audience or export compliance');
    console.log(beta.attributes.internalBuildState, beta.attributes.externalBuildState);
    ready = listed && beta.attributes.internalBuildState === 'IN_BETA_TESTING' && stage === 'COMPLETE';
  }
  return {next, found, receipt, stage, ready, tester: members[0].id};
}

function devConfig(root, build, generated = false) {
  need(secrets, 'Set SECRETS_DIR to the private dev configuration directory');
  const file = join(secrets, 'GoogleService-Info.plist');
  const cfg = plist(file);
  const expected = {BACKEND: 'dev', FIREBASE_API_KEY: cfg.API_KEY, FIREBASE_APP_ID: cfg.GOOGLE_APP_ID,
    FIREBASE_SENDER_ID: cfg.GCM_SENDER_ID, FIREBASE_PROJECT_ID: cfg.PROJECT_ID,
    FIREBASE_BUNDLE_ID: bundle, GOOGLE_CLIENT_ID: cfg.CLIENT_ID};
  const identity = read(join(root, 'ios/Flutter/Identity.xcconfig')).split('\n').map(s => s.trim());
  need(cfg.BUNDLE_ID === bundle && Object.values(expected).every(Boolean) &&
    identity.includes('DEVELOPMENT_TEAM = ' + team) && identity.includes('APP_BUNDLE_ID = ' + bundle) &&
    identity.includes('APP_DISPLAY_NAME = Fantasy Snow') &&
    identity.includes('GOOGLE_URL_SCHEME = ' + cfg.REVERSED_CLIENT_ID), 'Unexpected iOS configuration');
  const pairs = Object.entries(expected).map(([k,v]) => k + '=' + v);
  for (const v of Object.values(expected)) {
    if (v.length > 5) sensitive.add(v);
  }
  for (const p of pairs) sensitive.add(Buffer.from(p).toString('base64'));
  const match = entries => need(entries.sort().join('\n') === pairs.sort().join('\n'),
    'Expected exactly seven dev settings, no account, LOOKDEV or fallback override');
  if (generated) {
    const lines = read(join(root, 'ios/Flutter/Generated.xcconfig')).split('\n');
    need(['FLUTTER_TARGET=lib/main.dart', 'FLUTTER_BUILD_NAME=' + version, 'FLUTTER_BUILD_NUMBER=' + build]
      .every(v => lines.includes(v)), 'Check entry point or build number');
    const defines = lines.filter(l => l.startsWith('DART_DEFINES='));
    need(defines.length === 1, 'Missing generated Dart defines');
    match(defines[0].slice('DART_DEFINES='.length).split(',')
      .map(s => Buffer.from(s, 'base64').toString()).filter(s => !s.startsWith('FLUTTER_')));
    return;
  }
  const flags = run('test/game/tool/dev-defines.sh', [file], root).split(/\s+/);
  match(flags.map(s => s.replace(/^--dart-define=/, '')));
  return flags;
}

function checkApp(out, build, bundlePath, ipa) {
  const args = ['tool/check-release.py', bundlePath, '--archive', join(out, 'FantasySnowfall.xcarchive'),
    '--version', version, '--build', build, '--dev-secrets', secrets];
  if (ipa) args.push('--distribution', '--ipa', ipa, '--thinned-ipa', oneIpa(join(out, 'thin')));
  console.log(run('python3', args));
}

// Re-runnable on local exports without Apple credentials or network access.
function verify(out) {
  const build = read(join(out, 'number'));
  devConfig(join(out, 'app'), build, true);
  const actual = plist(join(out, 'export/ExportOptions.plist'));
  need(Object.entries(distribution).every(([k,v]) => actual[k] === v), 'Export options changed');
  const report = read(join(out, 'thin/App Thinning Size Report.txt'));
  const size = report.match(/^App size: .+$/m)?.[0];
  need(size && report.includes('device: iPhone16,1'), 'Missing iPhone 15 Pro size report');
  console.log('iPhone 15 Pro', size);
  const ipa = oneIpa(join(out, 'export'));
  const hash = sha(ipa);
  const tmp = mkdtempSync(join(out, 'audit-'));
  try {
    run('unzip', ['-tq', ipa]);
    run('ditto', ['-x', '-k', ipa, tmp]);
    checkApp(out, build, join(tmp, 'Payload/Runner.app'), ipa);
    need(sha(ipa) === hash, 'Package changed during verification');
    console.log('Audited IPA SHA-256', hash);
    return {ipa, hash};
  } finally {
    rmSync(tmp, {recursive: true});
  }
}

function archive(out, build, commit, auth) {
  const root = join(out, 'app');
  const tar = join(out, 'app.tar');
  run('git', ['-C', '..', 'archive', '-o', tar, commit, 'app']);
  run('tar', ['xf', tar, '-C', out]);
  rmSync(tar);
  const flags = devConfig(root, build);
  const f = args => run(flutter, ['--suppress-analytics', ...args], root);
  f(['pub', 'get', '--enforce-lockfile']);
  const spm = 'build/ios/SourcePackages';
  if (existsSync(join(app, spm))) {
    mkdirSync(join(root, 'build/ios'), {recursive: true});
    run('cp', ['-cR', join(app, spm), join(root, spm)]);
  }
  f(['build', 'ios', '--release', '--config-only', '--no-codesign', '--no-pub',
     '--target', 'lib/main.dart', '--build-name=' + version, '--build-number=' + build, ...flags]);
  devConfig(root, build, true);
  const xc = join(out, 'FantasySnowfall.xcarchive');
  console.log('Archiving', commit, version, build);
  run('xcodebuild', ['archive', '-workspace', 'ios/Runner.xcworkspace', '-scheme', 'Runner',
    '-configuration', 'Release', '-destination', 'generic/platform=iOS', '-archivePath', xc,
    '-derivedDataPath', join(out, 'derived'), '-clonedSourcePackagesDirPath', join(root, spm),
    '-disableAutomaticPackageResolution', '-skipPackageUpdates', ...auth.signing,
    'COMPILER_INDEX_STORE_ENABLE=NO'], root);
  devConfig(root, build, true);
  // Flutter and Xcode can migrate tracked project files. Fail on a change
  // even when the source worktree itself is still clean.
  for (const file of git('ls-files', '-z').split('\0').filter(Boolean)) {
    need(sha(join(app, file)) === sha(join(root, file)), 'Archive source changed: ' + file);
  }
  const bundlePath = join(xc, 'Products/Applications/Runner.app');
  run('codesign', ['--verify', '--deep', '--strict', bundlePath]);
  checkApp(out, build, bundlePath);
  const start = Date.now();
  for (const [path, options] of [['export', distribution], ['thin', thinning]]) {
    console.log('Exporting locally', path);
    const file = join(out, path + '.plist');
    run('plutil', ['-convert', 'xml1', '-o', file, '-'], app, JSON.stringify(options));
    run('xcodebuild', ['-exportArchive', '-archivePath', xc, '-exportOptionsPlist', file,
      '-exportPath', join(out, path), ...auth.signing], root);
  }
  return start;
}

// At selection the number must be completely free. After cloud signing
// only this export's empty reservation is acceptable, never an uploaded IPA.
export function checkNumber(build, snapshot, window) {
  need(!snapshot.found, 'Build already exists');
  if (!snapshot.receipt) {
    need(snapshot.next === Number(build), 'Choose the next unused build number');
    return;
  }
  const r = snapshot.receipt;
  const created = Date.parse(r.createdDate);
  need(window && snapshot.next === Number(build) + 1 && snapshot.stage === 'AWAITING_UPLOAD' &&
    !r.uploadedDate && r.platform === 'IOS' && r.cfBundleShortVersionString === version &&
    created >= window.start - 1000 && created <= window.end, 'Unexpected upload receipt');
}

async function upload(auth, build) {
  need(secrets && process.env.TESTFLIGHT_TESTER, 'Set SECRETS_DIR and TESTFLIGHT_TESTER');
  process.env.PATH = dirname(flutter) + ':' + process.env.PATH;
  run('git', ['fetch', 'origin', branch]);
  const commit = git('rev-parse', 'HEAD');
  const clean = () => need(git('branch', '--show-current') === branch &&
      git('rev-parse', 'HEAD') === commit && !git('status', '--porcelain'), 'Expected clean shared head');
  clean();
  need(git('rev-parse', 'FETCH_HEAD') === commit, 'Update to the shared head first');
  const initial = await status(auth, build);
  checkNumber(build, initial);
  console.log('Running make check and release tests');
  run('make', ['check', 'FLUTTER=' + flutter]);
  run('python3', ['-m', 'unittest', 'tool/test_release.py']);
  run(process.execPath, ['--test', 'tool/testflight.test.mjs']);
  clean();
  const out = join(app, '.cache/testflight', build + '-' + commit.slice(0, 10));
  mkdirSync(dirname(out), {recursive: true});
  mkdirSync(out);
  save(join(out, 'source'), commit + '\n');
  save(join(out, 'number'), build + '\n');
  console.log('Local export directory', out);
  const start = archive(out, build, commit, auth);
  const end = Date.now();
  const {ipa, hash} = verify(out);
  const latest = await status(auth, build);
  clean();
  need(latest.tester === initial.tester, 'Audience changed');
  checkNumber(build, latest, {start, end});
  need(sha(ipa) === hash, 'IPA changed before upload');
  save(join(out, 'transfer-start.json'), JSON.stringify({commit, version, build, hash}));
  console.log('Uploading the verified internal-only IPA once');
  run('xcrun', ['altool', '--upload-package', ipa, '--api-key', auth.kid, '--api-issuer',
    auth.issuer, '--p8-file-path', auth.key, '--wait', '--output-format', 'json'], out);
  for (let i = 0; i < 40; i++) {
    const result = await status(auth, build);
    need(result.tester === initial.tester, 'Review internal tester');
    if (result.ready) return console.log('Internal build available', version, build, commit, hash);
    await delay(30000);
  }
  throw new Error('Processing pending. Use --status, do not upload again.');
}

async function main() {
  process.umask(0o077);
  const [mode, value, ...extra] = process.argv.slice(2);
  need(value && !extra.length && (mode === '--verify' ||
       (['--upload', '--status'].includes(mode) && /^[1-9]\d*$/.test(value))),
       'Usage: node tool/testflight.mjs --status NUMBER | --verify DIR | --upload NUMBER');
  if (mode === '--verify') return verify(resolve(value));
  if (!process.env.FW_ASC_LOADED) {
    need(process.env.ASC_ENV_FILE, 'Set ASC_ENV_FILE to the trusted shell file');
    const r = spawnSync('/bin/bash', ['-c',
      'set +x; set -eu; . "$ASC_ENV_FILE" >/dev/null 2>&1; export ASC_UPLOAD_KEY_ID ASC_ISSUER_ID FW_ASC_LOADED=1; exec "$@"',
      'testflight', process.execPath, script, mode, value], {stdio: 'inherit'});
    process.exitCode = r.status ?? 1;
    return;
  }
  const auth = credentials();
  if (mode === '--status') return status(auth, value);
  return upload(auth, value);
}

if (process.argv[1] === script) {
  main().catch(e => {
    console.error('TestFlight stopped.', e.message);
    process.exitCode = 1;
  });
}
