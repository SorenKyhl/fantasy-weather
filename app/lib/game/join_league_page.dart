import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'backend/session.dart';
import 'design/design.dart';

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
  late final _code = TextEditingController(text: widget.session.invited);
  String? _error;
  late String _invited;

  @override
  void initState() {
    super.initState();
    _invited = widget.session.invited;
  }

  @override
  void didUpdateWidget(JoinLeaguePage old) {
    super.didUpdateWidget(old);
    // An invite link came while this page is open: its code.
    final invited = widget.session.invited;
    if (invited != _invited) {
      _invited = invited;
      _code.text = invited;
      _error = null;
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _join() {
    final short = _code.text.length < Session.codeLength;
    setState(
      () =>
          _error = short ? 'Enter all ${Session.codeLength} characters.' : null,
    );
    if (short) {
      Telemetry.event('client.form.refused', {
        'field': 'join.code',
        'reason': _code.text.isEmpty ? 'empty' : 'too_short',
        'length': _code.text.length,
      });
      return Haptics.play(Haptic.warning);
    }
    unawaited(widget.session.join(_code.text));
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    final code = Session.codeIn(text);
    Telemetry.event('client.invite.pasted', {
      'length': code.length,
      'full': code.length == Session.codeLength,
    });
    if (!mounted) return;
    setState(() {
      _error = code.isEmpty ? 'No code to paste. Copy the code first.' : null;
      if (code.isNotEmpty) _code.text = code;
    });
    if (code.length == Session.codeLength) _join();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return StepPage(
      padding: widget.padding,
      onBack: session.back,
      step: 4,
      center: true,
      action: PillButton(
        'Join league',
        id: 'join.join',
        haptic: Haptic.confirm,
        onTap: session.busy ? null : _join,
      ),
      children: [
        const Headline(['Enter', 'your code.']),
        const Gap.h(Space.s24),
        CodeEntry(
          id: 'join.code',
          controller: _code,
          length: Session.codeLength,
          alphabet: Session.codeAlphabet,
          error: _error ?? session.failure?.userMessage,
          onChanged: (_) {
            session.forget();
            setState(() => _error = null);
          },
          // The last box is full: no second tap is needed.
          onDone: (_) => session.busy ? null : _join(),
        ),
        Center(
          child: TextLink(
            'Paste code',
            id: 'join.paste',
            onTap: session.busy ? null : () => unawaited(_paste()),
          ),
        ),
      ],
    );
  }
}
