import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'backend/session.dart';
import 'design/design.dart';
import 'forms.dart';

/// Enter the invite code of a league.
class JoinLeaguePage extends StatefulWidget {
  const JoinLeaguePage({
    super.key,
    required this.session,
    required this.padding,
  });

  final Session session;
  final EdgeInsets padding;

  @override
  State<JoinLeaguePage> createState() => _JoinLeaguePageState();
}

class _JoinLeaguePageState extends State<JoinLeaguePage> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _join() {
    setState(() => _error = _code.text.trim().isEmpty ? 'Enter a code.' : null);
    formRefused('join.code', _code.text, _error);
    if (_error != null) return Haptics.play(Haptic.warning);
    unawaited(widget.session.join(_code.text));
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return StepPage(
      padding: widget.padding,
      onBack: session.back,
      step: 4,
      action: PillButton(
        'Join league',
        id: 'join.join',
        haptic: Haptic.confirm,
        onTap: session.busy ? null : _join,
      ),
      children: [
        const Headline(['Enter', 'your code.']),
        const Gap.h(Space.s20),
        InputField(
          id: 'join.code',
          label: 'Invite code',
          controller: _code,
          autofocus: true,
          capitals: TextCapitalization.none,
          error:
              _error ??
              switch (session.failure) {
                final failure? => '${failure.userMessage} ${failure.ref}',
                null => null,
              },
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _join(),
        ),
      ],
    );
  }
}
