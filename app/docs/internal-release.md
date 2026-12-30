# Internal TestFlight checks

Run from `app/` on the Mac. [Identity.xcconfig](../ios/Flutter/Identity.xcconfig) holds the app ID, name, team and automatic signing setting. Keep each archive, export, provisioning log and symbol file outside source control. Pin the agreed source revision before signing. Use the same version and a new build number for a later archive.

## Findings for the 0.1.0 (1) dry run at `e201e80`

These findings cover only the local export of this revision. It predates the Firebase integration. The approved real-league revision will need a fresh dependency and encryption review, a check of embedded privacy manifests and permission prompts, and a new size measurement on the exported IPA. Keep the export local until an upload is separately authorized.

The iOS app uses Apple HTTPS through [URLSession for weather](../ios/Runner/WeatherTransport.swift) and [imagery](../ios/Runner/MapLoader.swift). It requests public data with a generic client name. It has no account backend, custom encryption, VPN, encrypted chat or encrypted storage. The initial production dependencies supply Flutter, Cupertino components and icons, XML parsing and the distortion effect. Flutter ships networking capabilities in its engine. Our iOS requests do not use the Dart HTTP fallback, which remains available on other platforms.

The app's use of system HTTPS supports setting [ITSAppUsesNonExemptEncryption](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption) to false under [Apple's encryption guidance](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations). Recheck the actual dependency lock, generated plugin list and request paths before each release, especially when adding auth, cloud sync or analytics.

The [app manifest](../ios/Runner/PrivacyInfo.xcprivacy) declares [C617.1](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons) for timestamps in the app container. Weather refresh limits and the tile cache use those times locally. Flutter supplies its own manifest. The initial build has no tracking SDK or permission prompts. Sharing an app-generated image uses the system share sheet. If profile photos ship, check how the picker accesses photos and add purpose strings for the APIs actually requested.

## Profile picker added after the dry run

The player profile uses [image_picker](https://pub.dev/packages/image_picker#ios) with the system gallery. Keep `NSPhotoLibraryUsageDescription` in the built app even when [`requestFullMetadata`](https://pub.dev/documentation/image_picker/latest/image_picker/ImagePicker/pickImage.html) is false. Confirm that cancellation returns to the profile and that choosing a photo needs no broad library access. The profile does not use a camera, record audio or save images to Photos.

## Local checks

A device build without signing is enough to inspect the compiled settings, architectures, icons and manifests.

```sh
FLUTTER="$HOME/fvm/versions/3.50.4/bin/flutter"
"$FLUTTER" --suppress-analytics build ios --release --no-codesign --no-pub --build-name=0.1.0 --build-number=1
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
