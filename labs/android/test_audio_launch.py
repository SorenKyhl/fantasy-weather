"""Require evidence from the companion app, audio service and the real engine."""
import unittest

from audio_launch import APP, PLAYER, PLUGIN, focus, method_trace, samples


def trace(*extra):
    rows = ['*version', '2', 'data-file-overflow=false', '*methods']
    for idx, (owner, method) in enumerate([
        (APP+'.MainActivity', 'configureFlutterEngine'),
        (PLUGIN+'AudioplayersPlugin', 'onAttachedToEngine'),
        ('io.flutter.embedding.android.FlutterActivity', 'onFlutterUiDisplayed'), *extra,
    ]):
        rows.append(f'{hex(idx)}\t{owner}\t{method}\t()V')
    return ('\n'.join(rows)+'\n*end\n').encode()


class LaunchTest(unittest.TestCase):
    def test_registration_without_audio(self):
        data = trace((PLUGIN+'AudioContextAndroid', '<init>'))
        self.assertFalse(method_trace(data, False)['android_audio_methods'])
        for bad in (data[:-1], data.replace(b'false', b'true'), data.replace(b'onAttached', b'other'),
                    data.replace(b'onFlutterUiDisplayed', b'none')):
            with self.assertRaises(ValueError):
                method_trace(bad, False)

    def test_positive_control_and_cold_trace_differ(self):
        data = trace((PLUGIN+'AudioplayersPlugin', 'globalMethodHandler'),
                     (PLUGIN+'player.WrappedPlayer', '<init>'), ('android.media.AudioManager', 'getContext'))
        self.assertTrue(method_trace(data, True)['players_created'])
        with self.assertRaises(ValueError):
            method_trace(data, False)
        with self.assertRaises(ValueError):
            method_trace(trace(), True)
        for setter in (b'setMode', b'setSpeakerphoneOn', b'setCommunicationDevice'):
            with self.assertRaises(ValueError):
                method_trace(data.replace(b'getContext', setter), True)

    def test_audio_without_focus_and_transient_requests(self):
        for method in (('android.media.AudioAttributes$Builder', 'build'),
                       ('android.media.AudioManager', 'requestAudioFocus'),
                       ('android.media.AudioManager', 'setSpeakerphoneOn')):
            with self.assertRaises(ValueError):
                method_trace(trace(method), False)
        snapshot = f"""Audio Focus stack entries (last is top of stack):
pack: {PLAYER} -- gain: GAIN -- loss: none
No external focus policy
Events log: focus commands as seen by MediaFocusControl
00 requestAudioFocus() callingPack={PLAYER} req=1
01 requestAudioFocus() callingPack={APP} req=1
- Requested mode = MODE_NORMAL
- Actual mode = MODE_NORMAL"""
        fresh = f'02 requestAudioFocus() callingPack={APP} req=1'
        self.assertEqual(focus(snapshot+'\n'+fresh) - focus(snapshot), {fresh})
        for bad in (snapshot.replace('none', 'LOSS_TRANSIENT'), snapshot.replace(PLAYER, APP),
                    snapshot.replace('MODE_NORMAL', 'MODE_IN_CALL')):
            with self.assertRaises(ValueError):
                focus(bad)

    def test_playback_has_to_keep_advancing(self):
        log = 'grant 1\n'+'\n'.join(f'sample {i*250} {i*12000} 3 0 0' for i in range(4))
        self.assertEqual(samples(log)[-1], [750, 36000])
        for bad in ('', 'grant 1', log+'\nfocus -3', log.replace('24000', '12000'),
                    log.replace('3 0 0', '3 1 0'), log.replace('3 0 0', '2 0 0'),
                    log.replace('3 0 0', '3 0 3')):
            with self.assertRaises(ValueError):
                samples(bad)
