#!/usr/bin/env python3
"""Read a local Release Runner.app. Never signs, registers or uploads anything."""
import argparse
import base64
import datetime
import json
import plistlib
import re
import subprocess
import zipfile
from pathlib import Path
from urllib.parse import quote


DATA_KEY = "NSPrivacyCollectedDataType"
APP_DATA = {DATA_KEY + name for name in (
    "EmailAddress", "Name", "UserID", "PhotosorVideos", "ProductInteraction",
)}
APP_PURPOSES = {DATA_KEY + "PurposeAppFunctionality", DATA_KEY + "PurposeAnalytics"}

# Resource bundles for the linked iOS targets, including the native implementations
# of the Flutter plugins. A package being present in the lockfile is insufficient.
SDK_BUNDLES = (
    "AppAuth_AppAuth", "AppAuth_AppAuthCore", "Firebase_FirebaseAuth",
    "Firebase_FirebaseCore", "Firebase_FirebaseCoreExtension", "Firebase_FirebaseCoreInternal",
    "Firebase_FirebaseFirestore", "Firebase_FirebaseInstallations", "GTMAppAuth_GTMAppAuth",
    "GTMSessionFetcher_GTMSessionFetcherCore", "GoogleSignIn_GoogleSignIn",
    "GoogleUtilities_GoogleUtilities-AppDelegateSwizzler", "GoogleUtilities_GoogleUtilities-Environment",
    "GoogleUtilities_GoogleUtilities-Logger", "GoogleUtilities_GoogleUtilities-NSData",
    "GoogleUtilities_GoogleUtilities-Network", "GoogleUtilities_GoogleUtilities-Reachability",
    "GoogleUtilities_GoogleUtilities-UserDefaults", "Promises_FBLPromises",
    "google_sign_in_ios_google_sign_in_ios", "image_picker_ios_image_picker_ios",
    "leveldb_leveldb", "nanopb_nanopb", "path_provider_foundation_path_provider_foundation",
    "Frameworks/FirebaseFirestoreInternal.framework/FirebaseFirestoreInternal_Privacy",
    "Frameworks/absl.framework/xcprivacy", "Frameworks/grpc.framework/grpc",
    "Frameworks/grpcpp.framework/grpcpp", "Frameworks/openssl_grpc.framework/openssl_grpc",
)


def require(condition, message):
    if not condition:
        raise SystemExit("Release check failed: " + message)


def run(*args):
    result = subprocess.run(args, capture_output=True)
    require(result.returncode == 0, f"{args[0]} failed on {Path(args[-1]).name}")
    return result.stdout


def plist(path):
    return plistlib.loads(path.read_bytes())


def check_app_privacy(manifest):
    require(manifest.get("NSPrivacyTracking") is False, "app tracking")
    require(manifest.get("NSPrivacyTrackingDomains") == [], "app tracking domains")
    rows = manifest.get(DATA_KEY + "s")
    require(isinstance(rows, list) and len(rows) == len(APP_DATA), "app data type count")
    seen = set()
    for row in rows:
        require(isinstance(row, dict), "app data declaration")
        kind = row.get(DATA_KEY)
        require(isinstance(kind, str) and kind in APP_DATA and kind not in seen, "app data types")
        seen.add(kind)
        require(row.get(DATA_KEY + "Linked") is True, f"{kind} must be linked")
        require(row.get(DATA_KEY + "Tracking") is False, f"{kind} tracking")
        purposes = row.get(DATA_KEY + "Purposes")
        require(isinstance(purposes, list) and len(purposes) == len(APP_PURPOSES)
                and all(isinstance(p, str) for p in purposes) and set(purposes) == APP_PURPOSES,
                f"{kind} purposes")


def check_sdk_coverage(bundle):
    missing = [name for name in SDK_BUNDLES
               if not (bundle / (name + ".bundle/PrivacyInfo.xcprivacy")).is_file()]
    require(not missing, "missing SDK privacy manifest: " + ", ".join(missing))


def check_audio_and_sdks(bundle, info):
    require("NSMicrophoneUsageDescription" not in info, "review new microphone access")
    require("audio" not in info.get("UIBackgroundModes", []), "review background audio")
    manifests = sorted(bundle.rglob("*.xcprivacy"))
    collecting = 0
    for path in manifests:
        manifest = plist(path)
        require(not (manifest.get("NSPrivacyTracking") or manifest.get("NSPrivacyTrackingDomains")),
                f"review tracking in {path.relative_to(bundle)}")
        if manifest.get("NSPrivacyCollectedDataTypes"):
            collecting += 1
    effects = bundle / "Frameworks/App.framework/flutter_assets/assets/ui/sfx"
    wavs = list(effects.glob("*.wav"))
    print(f"Checked {len(manifests)} privacy manifest(s), {collecting} declaring collected data, no tracking declared")
    print(f"Lab WAV count {len(wavs)}, {sum(w.stat().st_size for w in wavs):,} bytes, "
          "no microphone usage description or background audio mode")


def check_bundle(bundle, identity, version, build):
    info = plist(bundle / "Info.plist")
    for field, value in {
        "CFBundleIdentifier": identity["APP_BUNDLE_ID"],
        "CFBundleName": "Fantasy Snowfall",
        "CFBundleDisplayName": identity["APP_DISPLAY_NAME"],
        "CFBundleShortVersionString": version,
        "CFBundleVersion": build,
        "CFBundleSupportedPlatforms": ["iPhoneOS"],
    }.items():
        require(info.get(field) == value, field)
    require(info.get("ITSAppUsesNonExemptEncryption") is False, "review encryption use")
    require("NSBonjourServices" not in info, "debug Dart service")
    require(not (bundle / "PlugIns").exists(), "review new embedded extensions")
    require(not list(bundle.rglob("*.p8")), "unexpected key")
    require(not list(bundle.rglob("kernel_blob.bin")), "debug kernel")
    for path in [bundle / info["CFBundleExecutable"],
                 bundle / "Frameworks/App.framework/App",
                 bundle / "Frameworks/Flutter.framework/Flutter"]:
        require(run("xcrun", "lipo", "-archs", path).split() == [b"arm64"], "arm64 " + path.name)
    print(f"{info['CFBundleDisplayName']} {version} ({build}), iPhoneOS, arm64, minimum iOS {info['MinimumOSVersion']}")
    print("Usage descriptions:", sorted(k for k in info if k.endswith("UsageDescription")))
    check_audio_and_sdks(bundle, info)
    check_sdk_coverage(bundle)
    entries = json.loads(run("xcrun", "assetutil", "--info", bundle / "Assets.car"))
    icons = [i for i in entries if i.get("Name") == "AppIcon" and i.get("AssetType") == "Icon Image"]
    require(any(i["PixelWidth"] == i["PixelHeight"] == 1024 for i in icons), "1024 px marketing icon")
    require(all(i.get("Opaque") is True for i in icons), "icon transparency")
    for root in [bundle, bundle / "Frameworks/Flutter.framework"]:
        manifest = plist(root / "PrivacyInfo.xcprivacy")
        require(manifest.get("NSPrivacyTracking") is False, "review tracking")
        if root == bundle:
            check_app_privacy(manifest)
        else:
            require(not manifest.get("NSPrivacyCollectedDataTypes"), "review Flutter data collection")
        reasons = {row["NSPrivacyAccessedAPIType"]: row["NSPrivacyAccessedAPITypeReasons"]
                   for row in manifest["NSPrivacyAccessedAPITypes"]}
        require("C617.1" in reasons.get("NSPrivacyAccessedAPICategoryFileTimestamp", []),
                "container file access")
    print("Opaque icons including 1024 px, five linked app data types, SDK manifests, encryption flag false")
    return bundle / info["CFBundleExecutable"]


def check_invites(info, signed, allowed, domains):
    key = "com.apple.developer.associated-domains"
    # Ordering can change when Xcode re-signs the archive. Require one claim
    # per host and reject omissions, duplicates, wildcards and extra domains.
    claims = signed.get(key)
    require(isinstance(claims, list) and domains
            and len(claims) == len(domains) == len(set(domains))
            and all(domain in claims for domain in domains), "signed invite domains")
    grant = allowed.get(key)
    grants = [grant] if isinstance(grant, str) else grant
    require(isinstance(grants, list) and ("*" in grants or all(d in grants for d in domains)),
            "Associated Domains missing from provisioning profile")
    require(info.get("FlutterDeepLinkingEnabled") is True, "Flutter invite handoff")
    require(sum("fantasysnowfall" in t.get("CFBundleURLSchemes", [])
                for t in info.get("CFBundleURLTypes", [])) == 1, "invite page fallback scheme")
    require(info.get("NSPhotoLibraryUsageDescription") == "Choose a photo for your avatar.",
            "avatar photo purpose")
    print(f"Signed {', '.join(domains)}, profile authorizes {'*' if '*' in grants else 'each host'}, "
          "Flutter link handling, invite fallback and avatar photo purpose verified")


def check_signing(bundle, identity, distribution, invite_domains):
    run("codesign", "--verify", "--deep", "--strict", bundle)
    signed = plistlib.loads(run("codesign", "-d", "--entitlements", ":-", bundle))
    profile = plistlib.loads(run("security", "cms", "-D", "-i", bundle / "embedded.mobileprovision"))
    if distribution:
        require("ProvisionedDevices" not in profile and not profile.get("ProvisionsAllDevices"), "profile type")
    require(profile["ExpirationDate"].replace(tzinfo=datetime.timezone.utc)
            > datetime.datetime.now(datetime.timezone.utc), "expired profile")
    team = identity["DEVELOPMENT_TEAM"]
    require(profile["TeamIdentifier"] == [team], "profile team")
    for entitlements in [signed, profile["Entitlements"]]:
        require(entitlements["application-identifier"] == team + "." + identity["APP_BUNDLE_ID"], "app ID")
        require(entitlements["com.apple.developer.team-identifier"] == team, "signing team")
        if distribution:
            require(not entitlements.get("get-task-allow"), "debug entitlement")
            require(entitlements.get("beta-reports-active") is True, "beta entitlement")
    if distribution:
        print("Deep signature, distribution profile, app and team entitlements, beta reports, no debugger")
    check_invites(plist(bundle / "Info.plist"), signed, profile["Entitlements"], invite_domains)


def uuids(executable):
    return set(re.findall(rb"UUID: ([A-Fa-f0-9-]+)", run("xcrun", "dwarfdump", "--uuid", executable)))


RELEASE_STRINGS = {
    "Continue with Google": 1, "Review tools": 0, "Components gallery": 0,
    "K7M2QX": 0, "Use the test account": 0, "Test Player": 0,
}


def check_dev_login(bundle, secrets):
    config = plist(secrets / "GoogleService-Info.plist")
    info = plist(bundle / "Info.plist")
    require(config["BUNDLE_ID"] == info["CFBundleIdentifier"], "dev bundle ID")
    scheme = ".".join(reversed(config["CLIENT_ID"].split(".")))
    require(scheme == config["REVERSED_CLIENT_ID"] and
            sum(scheme in t.get("CFBundleURLSchemes", []) for t in info["CFBundleURLTypes"]) == 1,
            "Google sign-in callback")
    strings = run("xcrun", "strings", "-a", bundle / "Frameworks/App.framework/App")
    require(all(config[k].encode() in strings for k in ("CLIENT_ID", "API_KEY", "GOOGLE_APP_ID", "PROJECT_ID")),
            "compiled dev configuration")
    counts = {s: strings.count(s.encode()) for s in RELEASE_STRINGS}
    require(counts == RELEASE_STRINGS, f"release strings {counts}")
    print("Dev login, callback and release strings verified", counts)


def forbidden_content(secrets):
    # The account and the server token are negative controls only. Never pass
    # them to Flutter, include them in a report, or echo matched bytes.
    values = {s for s, count in RELEASE_STRINGS.items() if not count}
    values.update(("BACKEND_EMAIL", "BACKEND_PASSWORD", "BACKEND_EMULATOR=", "LOOKDEV=",
                   "FeelLabView", "FeelDoorState", "FeelSound.close", "feel-open.txt",
                   "game feel lab", "game-feel lab", "walk-account", "@example.test",
                   ".iam.gserviceaccount.com", '"private_key":', '"private_key_id":',
                   '"type":"service_account"', '"type": "service_account"', '"password":"',
                   'PRIVATE KEY-----', 'PRIVATE KEY BLOCK-----', '"refresh_token":"1//'))
    account = (secrets / "dev-phone-account.txt").read_text().splitlines()
    fields = dict(line.split(":", 1) for line in account if ":" in line)
    token = (secrets / "mixpanel-token-dev.txt").read_text().strip()
    require(len(token) > 4, "missing dev token for scan")
    values.add(token)
    for field in ("email", "password"):
        value = fields.get(field, "").strip()
        require(len(value) > 4, "missing test account for scan")
        values.update((value, quote(value, safe="")))
        for form in (value, f"BACKEND_{field.upper()}={value}"):
            values.add(base64.b64encode(form.encode()).decode().rstrip("="))
    patterns = [re.escape(s.encode(enc).lower()) for s in values for enc in ("utf8", "utf-16le", "utf-16be")]
    return re.compile(b"|".join(patterns))


def check_package(ipa, bundle, secrets):
    markers = forbidden_content(secrets)
    private = re.compile(r"\.(p8|p12|key|pem|env|mobileconfig|jks|keystore)$|GoogleService-Info\.plist"
                         r"|service[-_]account|dev-phone-account|secrets-local|(^|/)\.env", re.I)
    with zipfile.ZipFile(ipa) as package:
        seen = set()
        for entry in package.infolist():
            if entry.is_dir():
                continue
            name = entry.filename
            require(not private.search(name), "unexpected private file")
            require(name not in seen and not name.startswith("/") and ".." not in Path(name).parts,
                    "ambiguous IPA member")
            seen.add(name)
            data = package.read(entry)
            require(data == (bundle.parent.parent / name).read_bytes(), "IPA member differs from extraction")
            require(not markers.search(name.encode().lower()) and not markers.search(data.lower()),
                    "credential, test or lab marker in IPA")
        require("Payload/Runner.app/Frameworks/App.framework/App" in seen, "missing release executable")
    print(f"Scanned {len(seen)} IPA files including Flutter assets")


def check_thinning(ipa, bundle):
    release = plist(bundle / "Info.plist")
    with zipfile.ZipFile(ipa) as archive:
        require(archive.testzip() is None, "damaged thinned package")
        thin = plistlib.loads(archive.read("Payload/Runner.app/Info.plist"))
        for key in ("CFBundleIdentifier", "CFBundleVersion", "CFBundleShortVersionString"):
            require(thin[key] == release[key], "thinned identity")
        expanded = sum(item.file_size for item in archive.infolist())
    print(f"Thinned IPA {ipa.stat().st_size:,} bytes compressed, {expanded:,} bytes expanded")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path, help="device .app, or Payload/Runner.app after export")
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--distribution", action="store_true", help="require a verified App Store signature")
    parser.add_argument("--invite-domain", action="append", dest="invite_domains",
                        help="repeat once per required signed applinks entry and provisioning grant")
    parser.add_argument("--archive", type=Path, help="check the matching Runner dSYM in this xcarchive")
    parser.add_argument("--dev-secrets", type=Path, help="verify dev Google login and production strings")
    parser.add_argument("--ipa", type=Path, help="scan this exported package against local negative controls")
    parser.add_argument("--thinned-ipa", type=Path, help="verify the local thinning estimate is for this build")
    args = parser.parse_args()
    config = Path(__file__).resolve().parents[1] / "ios/Flutter/Identity.xcconfig"
    identity = dict(line.strip().split(" = ", 1) for line in config.read_text().splitlines() if " = " in line)
    binary = check_bundle(args.bundle, identity, args.version, args.build)
    if args.dev_secrets:
        check_dev_login(args.bundle, args.dev_secrets)
    if args.thinned_ipa:
        check_thinning(args.thinned_ipa, args.bundle)
    if args.ipa:
        require(args.dev_secrets and args.distribution and args.archive, "IPA scan needs dev controls and archive")
        check_package(args.ipa, args.bundle, args.dev_secrets)
        archived = args.archive / "Products/Applications/Runner.app"
        for entry in ("Runner", "Frameworks/App.framework/App", "Frameworks/Flutter.framework/Flutter"):
            ids = uuids(archived / entry)
            require(ids and ids == uuids(args.bundle / entry), "changed executable after export")
    if args.distribution or args.invite_domains:
        # The release command pins its own list. A standalone distribution
        # audit still checks the IPA against the checked-out Runner target.
        domains = args.invite_domains or plist(config.parents[1] / "Runner/Runner.entitlements").get(
            "com.apple.developer.associated-domains")
        check_signing(args.bundle, identity, args.distribution, domains)
    if args.archive:
        symbols = args.archive / "dSYMs/Runner.app.dSYM"
        ids = uuids(binary)
        require(ids and ids <= uuids(symbols), "matching Runner dSYM")
        print("Runner dSYM matches the executable")


if __name__ == "__main__":
    main()
