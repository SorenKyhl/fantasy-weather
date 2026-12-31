import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_look.dart';
import 'feel_menu.dart';
import 'feel_parts.dart';
import 'feel_sound.dart';

/// The door to the game-feel lab, over the look development controls:
/// League, Settings, Look development controls. The lab covers the screen
/// and changes nothing in the game.
///
/// A capture opens the lab with no tap: the file `feel-open.txt` in the
/// app's temporary folder names a page ("board:A:welcome",
/// "moment:launch"), and a second line "reduced" sets Reduce Motion. Each
/// play of a moment then writes its frame cost and its sound cues to
/// `feel-<moment>.json` in the same folder.
///
/// A capture over the live globe: the file `feel-globe.txt` names a
/// moment in the same way. The door over the look development controls
/// then opens on it by itself, with no lab controls, and the moment waits
/// for the globe's models and shows the film's start mark until it plays.
class FeelDoor extends StatefulWidget {
  const FeelDoor({
    super.key,
    required this.child,
    this.button = false,
    this.cast,
  });

  /// The live globe's cast, where the globe lies under the door: the
  /// lab's moments then play the 3D mascot over it.
  final GlobeCast? cast;

  final Widget child;

  /// True where the door shows its button: over the look development
  /// controls. At the root of the app it opens only for a capture.
  final bool button;

  @override
  State<FeelDoor> createState() => _FeelDoorState();
}

class _FeelDoorState extends State<FeelDoor> {
  // A release build has no lab at its root: only a build with the look
  // development controls reads the capture's order.
  static const _lookDev = !kReleaseMode || bool.fromEnvironment('LOOKDEV');

  @override
  void dispose() {
    // "Back to the game" takes the door away with the lab still open.
    if (_open) unawaited(FeelSound.close());
    super.dispose();
  }

  static List<String> _read(String name) =>
      switch (File('${Directory.systemTemp.path}/$name')) {
        final file when _lookDev && file.existsSync() => file.readAsLinesSync(),
        _ => const <String>[],
      };
  static final _root = _read('feel-open.txt');
  static final _globe = _read('feel-globe.txt');

  /// The capture's order for this door: over the look development
  /// controls, where the globe is, or at the root.
  List<String> get _order => widget.button ? _globe : _root;
  String? get _capture => _order.firstOrNull;
  late bool _open = _capture != null;

  /// The phone's own top inset, over the door.
  double _inset = 0;

  @override
  Widget build(BuildContext context) {
    if (_open) {
      // Over the look development controls the shell keeps its own
      // "Back to the game" button on top: the lab starts under it.
      final media = MediaQuery.of(context);
      _inset = media.padding.top;
      return MediaQuery(
        data: media.copyWith(
          padding: media.padding.copyWith(
            // The lower edge of that button in the shell, and some air.
            top: widget.button
                ? Space.top(media.padding.top) +
                      Sizes.underHeader +
                      Sizes.smallButton +
                      Space.s8
                : media.padding.top,
          ),
        ),
        child: _lab(),
      );
    }
    if (!widget.button) return widget.child;
    return _closed(context);
  }

  Widget _lab() {
    {
      return FeelLabView(
        first: switch (_capture) {
          final page? => FeelPage.parse(page),
          null => const FeelPage.menu(),
        },
        bare: _capture != null,
        // The globe's models load before the film's play starts.
        wait: Duration(
          milliseconds: widget.button && _capture != null ? 3000 : 700,
        ),
        cast: widget.cast,
        // Over the look development controls the row over the shell's
        // button is free: the lab's controls go there, and the page has
        // all of the screen under the button.
        controlsTop: widget.button
            ? Space.top(_inset) + (Sizes.underHeader - 36) / 2
            : null,
        reduced: _order.contains('reduced') ? true : null,
        onClose: () {
          unawaited(FeelSound.close());
          setState(() => _open = false);
        },
        onFrames: (moment, frames) =>
            File(
              '${Directory.systemTemp.path}/feel-${moment.name}.json',
            ).writeAsStringSync(
              jsonEncode({
                'moment': moment.name,
                'frames': frames.count,
                'worst_ms': frames.worst,
                'p99_ms': frames.p99,
                'over_8ms': frames.slow,
                'sounds_loaded': FeelSound.loaded,
                'sounds_started': FeelSound.started,
                'sounds_completed': FeelSound.completed,
                'sound_problem': FeelSound.problem.value,
                'sounds': [
                  for (final (at, sfx, rate) in FeelSound.played)
                    {'ms': at.inMilliseconds, 'sfx': sfx.name, 'rate': rate},
                ],
              }),
            ),
      );
    }
  }

  Widget _closed(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        // Left of the shell's "Back to the game" button, in its row: the
        // one place that no card, sheet or control of the globe uses.
        Positioned(
          left: Space.screen,
          top: Space.top(MediaQuery.paddingOf(context).top) + Sizes.underHeader,
          child: FeelButton(
            'Lab',
            look: FeelLook.recommended,
            height: Sizes.smallButton,
            wide: false,
            onTap: () => setState(() => _open = true),
          ),
        ),
      ],
    );
  }
}
