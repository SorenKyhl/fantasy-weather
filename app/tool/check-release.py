#!/usr/bin/env python3
"""Read a local Release Runner.app. Never signs, registers or uploads anything."""
import argparse
import datetime
import json
import plistlib
import re
import subprocess
from pathlib import Path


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


def check_distribution(bundle, identity):
    run("codesign", "--verify", "--deep", "--strict", bundle)
    signed = plistlib.loads(run("codesign", "-d", "--entitlements", ":-", bundle))
    profile = plistlib.loads(run("security", "cms", "-D", "-i", bundle / "embedded.mobileprovision"))
    require("ProvisionedDevices" not in profile and not profile.get("ProvisionsAllDevices"), "profile type")
    require(profile["ExpirationDate"].replace(tzinfo=datetime.timezone.utc)
            > datetime.datetime.now(datetime.timezone.utc), "expired profile")
    team = identity["DEVELOPMENT_TEAM"]
    require(profile["TeamIdentifier"] == [team], "profile team")
    for entitlements in [signed, profile["Entitlements"]]:
        require(entitlements["application-identifier"] == team + "." + identity["APP_BUNDLE_ID"], "app ID")
        require(entitlements["com.apple.developer.team-identifier"] == team, "signing team")
        require(not entitlements.get("get-task-allow"), "debug entitlement")
        require(entitlements.get("beta-reports-active") is True, "beta entitlement")
    print("Deep signature, distribution profile, app and team entitlements, beta reports, no debugger")


def uuids(executable):
    return set(re.findall(rb"UUID: ([A-Fa-f0-9-]+)", run("xcrun", "dwarfdump", "--uuid", executable)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path, help="device .app, or Payload/Runner.app after export")
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--distribution", action="store_true", help="require a verified App Store signature")
    parser.add_argument("--archive", type=Path, help="check the matching Runner dSYM in this xcarchive")
    args = parser.parse_args()
    config = Path(__file__).resolve().parents[1] / "ios/Flutter/Identity.xcconfig"
    identity = dict(line.strip().split(" = ", 1) for line in config.read_text().splitlines() if " = " in line)
    binary = check_bundle(args.bundle, identity, args.version, args.build)
    if args.distribution:
        check_distribution(args.bundle, identity)
    if args.archive:
        symbols = args.archive / "dSYMs/Runner.app.dSYM"
        ids = uuids(binary)
        require(ids and ids <= uuids(symbols), "matching Runner dSYM")
        print("Runner dSYM matches the executable")


if __name__ == "__main__":
    main()
