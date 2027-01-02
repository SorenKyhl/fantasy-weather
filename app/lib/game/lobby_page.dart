import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'backend/session.dart';
import 'design/design.dart';

/// The league waits for its teams. Its owner starts the draft when every
/// seat is taken.
class LobbyPage extends StatefulWidget {
  const LobbyPage({
    super.key,
    required this.session,
    required this.padding,
    this.share,
  });

  final Session session;
  final EdgeInsets padding;
  final ValueChanged<String>? share;

  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> {
  // The one question of this page: asked only where to leave is to delete
  // the league, which cannot be undone.
  bool _asking = false;

  void _leave() {
    final session = widget.session;
    if (session.busy) return;
    if (session.leavingDeletes && !_asking) {
      Telemetry.event('client.league.leave_asked', {'deletes': true});
      return setState(() => _asking = true);
    }
    unawaited(session.leaveLeague());
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final open = session.size - session.teams.length;
    final name = session.league?['name'] as String? ?? '';
    if (_asking) {
      return StepPage(
        padding: widget.padding,
        step: 5,
        action: PillButton(
          'Delete league',
          id: 'lobby.delete',
          haptic: Haptic.confirm,
          onTap: session.busy ? null : _leave,
        ),
        below: TextLink(
          'Cancel',
          id: 'lobby.delete_cancel',
          onTap: () => setState(() => _asking = false),
        ),
        children: [
          Headline(['Delete', '“$name”?']),
          const Gap.h(Space.s16),
          Text(
            'You are the only player. The league and its invite code go '
            'with you. You can’t undo this.',
            style: Txt.body.tint(Ink.soft),
          ),
          if (session.failure case final failure?) ...[
            const Gap.h(Space.s16),
            NoticeLine(failure.userMessage),
          ],
        ],
      );
    }
    return StepPage(
      padding: widget.padding,
      step: 5,
      action: session.owner
          ? Opacity(
              opacity: session.full ? 1 : Motion.aside,
              child: PillButton(
                session.full
                    ? 'Start the draft'
                    : 'Waiting for $open more ${open == 1 ? 'player' : 'players'}',
                id: 'lobby.start_draft',
                haptic: Haptic.confirm,
                onTap: session.full && !session.busy
                    ? session.startDraft
                    : null,
              ),
            )
          : Text(
              session.full
                  ? 'The league’s owner starts the draft.'
                  : 'Waiting for $open more ${open == 1 ? 'player' : 'players'}',
              textAlign: TextAlign.center,
              style: Txt.body.tint(Ink.soft),
            ),
      // A league that never fills must not hold a person: the way out.
      // The seat is free again, and the code still works for a way back.
      below: TextLink(
        'Leave league',
        id: 'lobby.leave',
        onTap: session.busy ? null : _leave,
      ),
      children: [
        Headline([name]),
        const Gap.h(Space.s8),
        Text(
          session.full
              ? 'Everyone is in.'
              : 'Send the link or the code to your friends.',
          style: Txt.body.tint(Ink.soft),
        ),
        const Gap.h(Space.s20),
        CodeCard(
          code: session.inviteCode,
          onShare: switch (widget.share) {
            final share? => () {
              Telemetry.event('client.invite.share_opened');
              share(session.inviteText);
            },
            null => null,
          },
          onCopy: () {
            unawaited(
              Clipboard.setData(ClipboardData(text: session.inviteCode)),
            );
            Telemetry.event('client.invite.copied');
          },
        ),
        const Gap.h(Space.s12),
        SeatDots(
          names: [
            for (final team in session.teams)
              team.data['name'] as String? ?? '',
          ],
          seats: session.size,
          photos: {
            for (final (i, team) in session.teams.indexed)
              if (session.photos[team.id] case final bytes?)
                i: MemoryImage(bytes),
          },
          characters: {
            for (final (i, team) in session.teams.indexed)
              i: ?session.characters[team.id],
          },
        ),
        if (session.failure case final failure?) ...[
          const Gap.h(Space.s16),
          NoticeLine(failure.userMessage),
        ],
      ],
    );
  }
}
