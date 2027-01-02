"""Exercise the read-only audio and privacy checks without a signing identity."""
import base64
import io
import plistlib
import runpy
import tempfile
import unittest
from contextlib import redirect_stdout
from copy import deepcopy
from pathlib import Path


release = runpy.run_path(str(Path(__file__).with_name("check-release.py")))
check = release["check_audio_and_sdks"]
privacy = release["check_app_privacy"]
key = "NSPrivacyCollectedDataType"
app_manifest = plistlib.loads(
    (Path(__file__).resolve().parents[1] / "ios/Runner/PrivacyInfo.xcprivacy").read_bytes()
)


class ReleaseChecks(unittest.TestCase):
    def test_every_invite_domain_needs_both_exact_claim_and_profile_grant(self):
        key = "com.apple.developer.associated-domains"
        links = ["applinks:fantasy-snowfall-dev.web.app",
                 "applinks:fantasysnow.com", "applinks:www.fantasysnow.com"]
        root = Path(__file__).resolve().parents[1] / "ios/Runner"
        signed = plistlib.loads((root / "Runner.entitlements").read_bytes())
        info = plistlib.loads((root / "Info.plist").read_bytes())
        check_invites = release["check_invites"]
        with redirect_stdout(io.StringIO()):
            for grant in ("*", ["*"], links, list(reversed(links))):
                check_invites(info, signed, {key: grant}, links)
            check_invites(info, {key: list(reversed(links))}, {key: links}, links)
        incomplete = [links[:i] + links[i + 1:] for i in range(len(links))]
        for grant in (None, False, [], links[0], [links[0]], ["applinks:example.org"], *incomplete):
            with self.subTest(grant=grant), self.assertRaisesRegex(SystemExit, "profile"):
                check_invites(info, signed, {key: grant}, links)
        for claim in (None, "*", ["*"], [links[0]], *incomplete, links + [links[1]],
                      [links[0], links[0], links[2]], [*links[:2], "applinks:*.fantasysnow.com"],
                      links[:2] + [links[2] + "?mode=developer"], links + ["applinks:example.org"]):
            with self.subTest(claim=claim), self.assertRaisesRegex(SystemExit, "signed invite"):
                check_invites(info, {key: claim}, {key: "*"}, links)
        for change in ({"FlutterDeepLinkingEnabled": False}, {"CFBundleURLTypes": []},
                       {"NSPhotoLibraryUsageDescription": "Choose a photo."}):
            with self.subTest(change=change), self.assertRaises(SystemExit):
                check_invites({**info, **change}, signed, {key: "*"}, links)

    def test_private_controls_and_lab_are_detected_in_packaged_bytes(self):
        with tempfile.TemporaryDirectory() as folder:
            secrets = Path(folder)
            token = secrets / "mixpanel-token-dev.txt"
            token.write_text("synthetic-control")
            account = secrets / "dev-phone-account.txt"
            account.write_text("email: fixture@invalid.test\npassword: sample pass\n")
            pattern = release["forbidden_content"](secrets)
            for value in ("synthetic-control", "fixture@invalid.test", "sample%20pass",
                          "-----BEGIN EC PRIVATE KEY-----", "Review tools", "FeelLabView",
                          base64.b64encode(b"BACKEND_PASSWORD=sample pass").decode()):
                for enc in ("utf8", "utf-16le", "utf-16be"):
                    self.assertIsNotNone(pattern.search(value.encode(enc).lower()))
            self.assertIsNone(pattern.search(b"Continue with Google".lower()))
            account.write_text("email: fixture@invalid.test\n")
            with self.assertRaisesRegex(SystemExit, "missing test account"):
                release["forbidden_content"](secrets)

    def test_exact_app_disclosures(self):
        manifest = deepcopy(app_manifest)
        rows = manifest[key + "s"]
        self.assertCountEqual([row[key] for row in rows], [
            key + kind for kind in ("EmailAddress", "Name", "UserID", "PhotosorVideos", "ProductInteraction")
        ])
        privacy(manifest)
        rows.reverse()
        rows[0][key + "Purposes"].reverse()
        privacy(manifest)

    def test_wrong_app_data_or_purpose_stops_release(self):
        for change in (
            {key: key + "DeviceID"}, {key + "Linked": False}, {key + "Tracking": True},
            {key + "Purposes": [key + "PurposeAnalytics"]},
            {key + "Purposes": [key + "PurposeAnalytics"] * 2},
            {key + "Purposes": [key + "PurposeAnalytics", key + "PurposeThirdPartyAdvertising"]},
        ):
            manifest = deepcopy(app_manifest)
            manifest[key + "s"][0].update(change)
            with self.subTest(change=change), self.assertRaises(SystemExit):
                privacy(manifest)
        rows = app_manifest[key + "s"]
        for change in (
            {key + "s": []}, {key + "s": rows[1:]}, {key + "s": rows + rows[:1]},
            {key + "s": rows[1:] + rows[1:2]}, {"NSPrivacyTracking": True},
            {"NSPrivacyTrackingDomains": ["example.org"]},
        ):
            with self.subTest(change=change), self.assertRaises(SystemExit):
                privacy({**app_manifest, **change})

    def test_path_provider_needs_its_own_sdk_manifest(self):
        with tempfile.TemporaryDirectory() as root:
            bundle = Path(root)
            for name in release["SDK_BUNDLES"]:
                path = bundle / (name + ".bundle/PrivacyInfo.xcprivacy")
                path.parent.mkdir(parents=True)
                path.write_bytes(plistlib.dumps({"NSPrivacyTracking": False}))
            coverage = release["check_sdk_coverage"]
            coverage(bundle)
            provider = bundle / "path_provider_foundation_path_provider_foundation.bundle"
            provider.rename(bundle / "Unrelated.bundle")
            with self.assertRaisesRegex(SystemExit, "path_provider_foundation"):
                coverage(bundle)

    def test_incidental_sound_requires_no_recording_or_background_access(self):
        for info in ({"NSMicrophoneUsageDescription": ""}, {"UIBackgroundModes": ["audio"]}):
            with self.subTest(info=info), self.assertRaises(SystemExit):
                check(Path("unused"), info)

    def test_nested_sdk_disclosure_and_sound_size(self):
        with tempfile.TemporaryDirectory() as root:
            bundle = Path(root)
            sdk = bundle / "Example.bundle/PrivacyInfo.xcprivacy"
            sdk.parent.mkdir()
            sdk.write_bytes(plistlib.dumps({"NSPrivacyCollectedDataTypes": [{}]}))
            effects = bundle / "Frameworks/App.framework/flutter_assets/assets/ui/sfx"
            effects.mkdir(parents=True)
            (effects / "tap.wav").write_bytes(b"test")
            with redirect_stdout(io.StringIO()) as output:
                check(bundle, {"UIBackgroundModes": ["remote-notification"]})
            self.assertIn("1 declaring collected data", output.getvalue())
            self.assertIn("Lab WAV count 1, 4 bytes", output.getvalue())
            for manifest in ({"NSPrivacyTracking": True}, {"NSPrivacyTrackingDomains": ["example.org"]}):
                sdk.write_bytes(plistlib.dumps(manifest))
                with self.subTest(manifest=manifest), self.assertRaisesRegex(SystemExit, "Example.bundle"):
                    check(bundle, {})
