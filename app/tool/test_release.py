"""Exercise the read-only audio and privacy checks without a signing identity."""
import io
import plistlib
import runpy
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path


check = runpy.run_path(str(Path(__file__).with_name("check-release.py")))["check_audio_and_sdks"]


class ReleaseChecks(unittest.TestCase):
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
