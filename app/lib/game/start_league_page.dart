import 'dart:async';

import 'package:flutter/widgets.dart';

import 'backend/session.dart';
import 'design/design.dart';
import 'forms.dart';

/// Name a league and choose how many teams it has.
class StartLeaguePage extends StatefulWidget {
  const StartLeaguePage({
    super.key,
    required this.session,
    required this.padding,
  });

  final Session session;
  final EdgeInsets padding;

  @override
  State<StartLeaguePage> createState() => _StartLeaguePageState();
}

class _StartLeaguePageState extends State<StartLeaguePage> {
  final _name = TextEditingController();
  String? _error;
  int _size = Session.sizes.last;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    setState(() => _error = Session.nameProblem(_name.text));
    formRefused('start.league_name', _name.text, _error);
    if (_error != null) return Haptics.play(Haptic.warning);
    unawaited(widget.session.create(_name.text, _size));
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return StepPage(
      padding: widget.padding,
      onBack: session.back,
      step: 4,
      action: PillButton(
        'Create league',
        id: 'start.create',
        haptic: Haptic.confirm,
        onTap: session.busy ? null : _create,
      ),
      children: [
        const Headline(['Name', 'your', 'league.']),
        const Gap.h(Space.s20),
        InputField(
          id: 'start.league_name',
          record: true,
          label: 'League name',
          controller: _name,
          autofocus: true,
          error:
              _error ??
              switch (session.failure) {
                final failure? => '${failure.userMessage} ${failure.ref}',
                null => null,
              },
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _create(),
        ),
        const Gap.h(Space.s20),
        const ColumnLabel('Teams'),
        const Gap.h(Space.s8),
        Row(
          children: [
            for (final size in Session.sizes)
              Padding(
                padding: const EdgeInsets.only(right: Space.s8),
                child: ChipButton(
                  '$size',
                  id: 'start.size',
                  data: {'size': size},
                  label: '$size teams',
                  accent: size == _size,
                  onTap: () => setState(() => _size = size),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
