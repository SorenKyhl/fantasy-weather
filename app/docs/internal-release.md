# Internal TestFlight checks

Run from `app/` on the Mac. [Identity.xcconfig](../ios/Flutter/Identity.xcconfig) holds the app ID, name, team and automatic signing setting. Keep each archive, export, provisioning log and symbol file outside source control. Pin the agreed source revision before signing. Use the same version and a new build number for a later archive.

## Internal builds from 0.1.0 (3) onward

The [release command](../tool/testflight.mjs) uses the App Store Connect API key for the archive, both local exports and the upload. It has no signed-in Xcode account fallback. On the release Mac, set these shell variables with tracing off.

- `ASC_ENV_FILE` points to a trusted shell file defining `ASC_UPLOAD_KEY_ID` and `ASC_ISSUER_ID`. Keep the matching key in Apple's standard `~/.appstoreconnect/private_keys/` directory.
- `SECRETS_DIR` points to the private folder containing `GoogleService-Info.plist`, `dev-phone-account.txt` and `mixpanel-token-dev.txt`. Only the plist goes to `dev-defines.sh`. The checker searches for the account and server token to reject accidental inclusion.
- `TESTFLIGHT_TESTER` is the approved sole tester's full name as it appears in App Store Connect. The comparison is local.

Export the variables in the shell. These commands inspect an existing build or a local release directory without uploading. `--status` reads the English notes and reports whether they match the local file.

```sh
node tool/testflight.mjs --status 3
node tool/testflight.mjs --verify "$RELEASE_DIR"
```

### What to Test is required for every build

Commit `app/docs/release-notes/<build number>.md` with the release. Use [build 2](release-notes/2.md) and [build 3](release-notes/3.md) as examples. The file contains the exact plain text players will see. Start with what changed for them since the last build. Omit commit IDs, signing details and internal terms. Put `Please test` on its own line, followed by two to four short actions, one per line starting with a hyphen or bullet and a space. The limit is 4,000 characters.

After explicit approval of the next build, run one command from the clean shared branch tip. Supply the approved integer as `BUILD_NUMBER`. The command checks the numbered file before connecting to Apple or building. It refuses missing, empty, oversized or malformed notes, a used number or an unexpected audience.

```sh
node tool/testflight.mjs --upload "$BUILD_NUMBER"
```

The command runs `make check`, builds a tracked copy of the selected commit, checks the dev settings and exports locally. It verifies the signatures, privacy declarations, login strings, embedded assets and iPhone 15 Pro size estimate before sending that exact IPA once. The dev settings leave LOOKDEV off and NOAA fallback at its default. When onboarding changes, also walk the normal sign-in path on the simulator.

### Invite links and photos

Runner uses [the same entitlement file](../ios/Runner/Runner.entitlements) in Debug, Profile and Release. The release command checks the archive and the exported app. Both signatures must claim each of these entries exactly once, in any order.

- `applinks:fantasy-snowfall-dev.web.app`
- `applinks:fantasysnow.com`
- `applinks:www.fantasysnow.com`

Apple’s [provisioning profile allowlist](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles) can grant `*` or authorize each entry explicitly. A missing grant, a wildcard in the signed app, a developer-mode suffix or an extra domain stops the release.

Check each [invite host](../../backend/docs/invite-links.md) before sending links from it. Over HTTPS, `/.well-known/apple-app-site-association` must return JSON without a redirect and authorize `7JTEG44RSW.com.mcmackmedia.fantasysnowfall` for `/j/*`. Flutter handles the incoming link. The page’s “Open the app” button uses `fantasysnowfall://j/<code>`, where `j` is the host. Keep the Google callback scheme separate. Test joining with a synthetic code and keep real invites out of logs.

The photo prompt reads “Choose a photo for your avatar.” The [privacy manifest](../ios/Runner/PrivacyInfo.xcprivacy) includes linked photos or videos for app functionality and analytics. The checker verifies both the purpose text and the declared data types.

The first January 2 local signing rehearsal used only the dev host. The [origin](https://fantasy-snowfall-dev.web.app/.well-known/apple-app-site-association) and [Apple CDN](https://app-site-association.cdn-apple.com/a/v1/fantasy-snowfall-dev.web.app) served identical association files. The three-host release check rejects that earlier single-host IPA even though its embedded profile grants `*`.

After processing, the command creates or updates only the build’s `en-US` What to Test entry in App Store Connect. It reports success only after a separate read returns the exact file text with line endings normalized and outer whitespace removed.

### Recover a missing note without uploading again

The archive, symbols, packages, source revision and transfer checksum stay under `.cache/testflight/`. Cloud signing can reserve a build number during local export. If transport stops or processing takes longer than expected, run `--status` against that number and inspect the receipt. Once the build is valid and in internal testing, use the notes command to finish an interrupted release or make an approved correction.

```sh
node tool/testflight.mjs --notes "$BUILD_NUMBER"
node tool/testflight.mjs --status "$BUILD_NUMBER"
```

The notes command needs `ASC_ENV_FILE` and `TESTFLIGHT_TESTER`. It skips a write when the text already matches. Check for `matchesFile: true`. It never uploads a binary, changes another language, edits testers or groups, or submits anything for review.

## Findings for the 0.1.0 (1) dry run at `e201e80`

These findings cover only the local export of this revision. It predates the Firebase integration. The approved real-league revision will need a fresh dependency and encryption review, a check of embedded privacy manifests and permission prompts, and a new size measurement on the exported IPA. Keep the export local until an upload is separately authorized.

The iOS app uses Apple HTTPS through [URLSession for weather](../ios/Runner/WeatherTransport.swift) and [imagery](../ios/Runner/MapLoader.swift). It requests public data with a generic client name. It has no account backend, custom encryption, VPN, encrypted chat or encrypted storage. The initial production dependencies supply Flutter, Cupertino components and icons, XML parsing and the distortion effect. Flutter ships networking capabilities in its engine. Our iOS requests do not use the Dart HTTP fallback, which remains available on other platforms.

The app's use of system HTTPS supports setting [ITSAppUsesNonExemptEncryption](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption) to false under [Apple's encryption guidance](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations). Recheck the actual dependency lock, generated plugin list and request paths before each release, especially when adding auth, cloud sync or analytics.

The [app manifest](../ios/Runner/PrivacyInfo.xcprivacy) declares [C617.1](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons) for timestamps in the app container. Weather refresh limits and the tile cache use those times locally. Flutter supplies its own manifest. The initial build has no tracking SDK or permission prompts. Sharing an app-generated image uses the system share sheet. If profile photos ship, check how the picker accesses photos and add purpose strings for the APIs actually requested.

## Photo picker in builds 2 and 3

These builds used [image_picker](https://pub.dev/packages/image_picker#ios) with the system gallery. They predate invite links and the new photo prompt, so the current release checker will flag their missing invite entitlement.

## Game feel audio after the dry run

The sound lab is gated in Release. Flutter still registers
[audioplayers_darwin 6.5.0](https://pub.dev/packages/audioplayers_darwin/versions/6.5.0)
when the engine starts. Its initializer selects playback. Immediately after
registration [AppDelegate](../ios/Runner/AppDelegate.swift) restores
[ambient](https://developer.apple.com/documentation/AVFAudio/AVAudioSession/Category-swift.struct/ambient)
without activating the session. This respects Silent Mode and shares output
with a music app. Keep the options empty in Swift and Dart. Apple makes
[mixing implicit for ambient](https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/mixwithothers).
The iOS channel `fantasy_weather/audio` accepts only `release` with null
arguments. Call it after the lab has stopped its players. It deactivates the
session without changing the category. A successful call returns null.

Before releasing a new player version, start another audio source, cold
launch the game and visit the globe without opening the lab. Check for
`AVAudioSession` category and activation calls from before engine registration.
Expect ambient and zero activations. In a look development build, play the
same effects with the ringer off and on. Verify that only the effects mute.
Close during playback, reopen quickly, play again and close. Check that the
last session call deactivates and no delayed callback reactivates it.

### Release size and privacy

Compared unsigned arm64 device Release builds with identical development
defines, Flutter 3.50.4 and no lab override. These are file bytes in Runner.app
before signing, compression or App Thinning. The change includes the lab UI.

| Content | Before `478c6f1` | After `c10664c` | Increase |
| --- | ---: | ---: | ---: |
| 13 WAVs | 0 | 407,614 | 407,614 |
| Lab art | 0 | 166,095 | 166,095 |
| App.framework executable | 6,340,944 | 6,720,720 | 379,776 |
| Runner executable | 16,275,488 | 16,330,688 | 55,200 |
| objective_c.framework | 0 | 190,269 | 190,269 |
| Other files | 55,569,156 | 55,574,303 | 5,147 |
| **Total** | **78,185,588** | **79,389,689** | **1,204,101** |

Both builds contain the same 34 privacy manifests. Five declare data
collection across Firebase Auth, Installations, Firestore, Firestore Internal
and Google Sign-In. None declares tracking or tracking domains. The only
purpose string is for photo library access. Neither build requests microphone
access or background audio. Review the actual app data flows for the App Store
privacy answers as well as the SDK disclosures.

**Check before submission.** [Apple lists path_provider and path_provider_ios](https://developer.apple.com/support/third-party-SDK-requirements/)
among SDKs requiring manifests. The sound cache adds path_provider 2.1.7.
Its [Foundation implementation](https://pub.dev/packages/path_provider_foundation/changelog)
2.6.1 uses direct FFI. The build has no separate path_provider plug-in,
framework or manifest. Confirm coverage in the named archive and Xcode
privacy report before uploading. If unresolved, test a compatible
implementation that includes its own SDK manifest with the dependency owner.

## Local checks

A device build without signing is enough to inspect the compiled settings, architectures, icons and manifests.
Use the approved local Google configuration through the same helper as the
game. Run in Bash with shell tracing off. Omit the optional test account and
all look development flags for the archive.

```bash
FLUTTER="$HOME/fvm/versions/3.50.4/bin/flutter"
read -r -a config <<< "$(test/game/tool/dev-defines.sh "$PLIST")"
"$FLUTTER" --suppress-analytics build ios --release --no-codesign --no-pub --build-name=0.1.0 --build-number=1 "${config[@]}"
python3 tool/check-release.py build/ios/iphoneos/Runner.app --version 0.1.0 --build 1
```

For the approved archive use the Release scheme on generic iOS. Export locally with method `app-store-connect`, destination `export`, automatic signing, `testFlightInternalTestingOnly` true and `manageAppVersionAndBuildNumber` false. Confirm the resolved app ID and team before allowing provisioning. Preserve the original archive and dSYMs.

Run these checks on the actual exported IPA. Supply a new empty directory for `CHECK`. The profile, signature and symbols checks apply to the distributed app after Xcode re-signs it.

```sh
unzip -tq "$IPA"
ditto -x -k "$IPA" "$CHECK"
python3 tool/check-release.py "$CHECK/Payload/Runner.app" --version 0.1.0 --build 1 --distribution --archive "$ARCHIVE"
shasum -a 256 "$IPA"
```

[The checker](../tool/check-release.py) only reads local files. It cannot establish server acceptance. Verify the matching record and unused build number separately in App Store Connect before any approved upload. Keep uploads, tester changes and review submissions separate.
