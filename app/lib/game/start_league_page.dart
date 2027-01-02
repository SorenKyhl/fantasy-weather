import 'dart:async';

import 'package:flutter/widgets.dart';

import 'backend/session.dart';
import 'design/design.dart';
import 'forms.dart';
import 'team_names.dart';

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
  bool _info = false;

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
                final failure? => failure.userMessage,
                null => null,
              },
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _create(),
        ),
        const Gap.h(Space.s4),
        Wrap(
          spacing: Space.s8,
          children: [
            for (final (i, idea) in NameIdeas.leagues.take(4).indexed)
              ChipButton(
                idea,
                id: 'start.name_idea',
                data: {'index': i},
                label: 'Use the name $idea',
                onTap: () => setState(() {
                  _name.text = idea;
                  _error = null;
                  session.forget();
                }),
              ),
          ],
        ),
        const Gap.h(Space.s16),
        Row(
          children: [
            const ColumnLabel('Players'),
            RoundButton(
              GameIcon.info,
              id: 'start.players_info',
              label: 'About players',
              color: Ink.clear,
              ink: Ink.soft,
              onTap: () {
                // The keyboard goes, so the card has room.
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => _info = !_info);
              },
            ),
            const Spacer(),
            CountStepper(
              id: 'start.size',
              value: _size,
              values: Session.sizes,
              unit: 'players',
              onChanged: (size) => setState(() => _size = size),
            ),
          ],
        ),
        Appear(
          child: _info
              ? const Padding(
                  key: ValueKey('info'),
                  padding: EdgeInsets.only(top: Space.s8),
                  child: InfoCard(
                    title: 'Players',
                    body:
                        'Everyone in the league, you included. Each player '
                        'has one team of 8 cities and plays another player '
                        'each week.',
                  ),
                )
              : null,
        ),
      ],
    );
  }
}
