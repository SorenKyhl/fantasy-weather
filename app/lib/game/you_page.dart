import 'dart:async';

import 'package:flutter/widgets.dart';

import 'backend/session.dart';
import 'design/design.dart';
import 'forms.dart';

/// The person's name, a character for their picture, and their team's name.
class YouPage extends StatefulWidget {
  const YouPage({super.key, required this.session, required this.padding});

  final Session session;
  final EdgeInsets padding;

  @override
  State<YouPage> createState() => _YouPageState();
}

class _YouPageState extends State<YouPage> {
  late final _name = TextEditingController(text: widget.session.displayName);
  late final _team = TextEditingController(text: widget.session.teamName);
  String? _nameError, _teamError;

  @override
  void dispose() {
    _name.dispose();
    _team.dispose();
    super.dispose();
  }

  void _continue() {
    setState(() {
      _nameError = Session.nameProblem(_name.text);
      _teamError = Session.nameProblem(_team.text);
    });
    if (_nameError != null || _teamError != null) {
      formRefused('you.name', _name.text, _nameError);
      formRefused('you.team', _team.text, _teamError);
      return Haptics.play(Haptic.warning);
    }
    unawaited(widget.session.saveYou(_name.text, _team.text));
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return StepPage(
      padding: widget.padding,
      onBack: session.back,
      step: 3,
      action: PillButton(
        'Continue',
        id: 'you.continue',
        onTap: session.busy ? null : _continue,
      ),
      children: [
        const Headline(['Who’s', 'playing?']),
        const Gap.h(Space.s20),
        Center(
          child: AvatarDot(
            session.character,
            size: Sizes.mascotSmall,
            // A new photo in the same file is a new picture.
            photo: switch (session.photo) {
              final file? => MemoryImage(file.readAsBytesSync()),
              null => null,
            },
            id: 'you.photo',
            onTap: session.pickPhoto == null ? null : session.choosePhoto,
          ),
        ),
        if (session.pickPhoto != null)
          Center(
            child: TextLink(
              'Choose a photo',
              id: 'you.choose_photo',
              onTap: session.choosePhoto,
            ),
          ),
        const Gap.h(Space.s6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final model in AvatarDot.characters.take(6))
              AvatarDot(
                model,
                selected: model == session.character && session.photo == null,
                id: 'you.character',
                onTap: () => session.choose(model),
              ),
          ],
        ),
        const Gap.h(Space.s20),
        InputField(
          id: 'you.name',
          record: true,
          label: 'Name',
          controller: _name,
          error: _nameError,
          onChanged: (_) => setState(() => _nameError = null),
        ),
        const Gap.h(Space.s16),
        InputField(
          id: 'you.team',
          record: true,
          label: 'Team name',
          controller: _team,
          error:
              _teamError ??
              switch (session.failure) {
                final failure? => '${failure.userMessage} ${failure.ref}',
                null => null,
              },
          onChanged: (_) => setState(() => _teamError = null),
          onSubmitted: (_) => _continue(),
        ),
      ],
    );
  }
}
