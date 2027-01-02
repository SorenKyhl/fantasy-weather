import 'dart:async';

import 'package:flutter/widgets.dart';

import '../design.dart';

/// The invite code of a league, to read aloud and to send: one box for
/// each character, a button beside them that copies the code, and one
/// button under them that shares the league's invite link.
class CodeCard extends StatefulWidget {
  const CodeCard({
    super.key,
    required this.code,
    required this.onCopy,
    this.onShare,
  });

  final String code;
  final VoidCallback onCopy;
  final VoidCallback? onShare;

  /// How long the check mark stays after a copy.
  static const shows = Duration(seconds: 2);

  @override
  State<CodeCard> createState() => _CodeCardState();
}

class _CodeCardState extends State<CodeCard> {
  bool _copied = false;
  Timer? _back;

  void _copy() {
    widget.onCopy();
    Haptics.play(Haptic.success);
    setState(() => _copied = true);
    _back?.cancel();
    _back = Timer(CodeCard.shows, () => setState(() => _copied = false));
  }

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Ink.card,
        borderRadius: Corners.r20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: ColumnLabel('Invite code')),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: CodeBoxes(code: widget.code, length: widget.code.length),
              ),
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: _copied ? 'Copied' : 'Copy the code',
                excludeSemantics: true,
                child: Tap(
                  id: 'invite.copy',
                  onTap: _copy,
                  press: true,
                  // The copy itself speaks, when it is done.
                  haptic: Haptic.none,
                  child: SizedBox.square(
                    dimension: 44,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: reduced ? Motion.quick : Motion.grow,
                        switchInCurve: Motion.arrive,
                        switchOutCurve: Motion.ease,
                        transitionBuilder: (child, shown) => FadeTransition(
                          opacity: shown,
                          child: reduced
                              ? child
                              : ScaleTransition(
                                  scale: Tween(
                                    begin: Motion.small,
                                    end: 1.0,
                                  ).animate(shown),
                                  child: child,
                                ),
                        ),
                        child: Container(
                          key: ValueKey(_copied),
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _copied ? Ink.accentWash : Ink.second,
                          ),
                          child: GameIconView(
                            _copied ? GameIcon.check : GameIcon.copy,
                            color: _copied ? Ink.accentBright : Ink.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (widget.onShare != null) ...[
            const SizedBox(height: 16),
            PillButton(
              'Share invite link',
              id: 'invite.share',
              onTap: widget.onShare,
            ),
          ],
        ],
      ),
    );
  }
}
