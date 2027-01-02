import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'backend/session.dart';
import 'design/design.dart';
import 'forms.dart';
import 'photo_page.dart';
import 'photos.dart';
import 'team_names.dart';

/// The person's name, a character for their picture, and their team's name.
class YouPage extends StatefulWidget {
  const YouPage({
    super.key,
    required this.session,
    required this.padding,
    this.cropper,
  });

  /// For a test: see [PhotoPage.cropper].
  final Future<Uint8List?> Function(Uint8List photo, PhotoCrop crop)? cropper;

  final Session session;
  final EdgeInsets padding;

  @override
  State<YouPage> createState() => _YouPageState();
}

class _YouPageState extends State<YouPage> {
  late final _name = TextEditingController(text: widget.session.displayName);
  late final _team = TextEditingController(text: widget.session.teamName);
  String? _nameError, _teamError;

  // The names that the page offered, the newest last. The field takes a
  // new one only while its text is still the last one offered: what a
  // person typed is never replaced.
  final _offered = <String>[];
  int _asked = 0;
  double _turns = 0;

  // The photo page is over this one. Its photo lands in the avatar.
  bool _choosing = false;
  final _avatar = GlobalKey();

  void _choose() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _choosing = true);
  }

  Rect? _landing() {
    final box = _avatar.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    // The circle in the middle of the avatar's part.
    return Rect.fromCenter(
      center: box.localToGlobal(box.size.center(Offset.zero)),
      width: Sizes.mascotSmall,
      height: Sizes.mascotSmall,
    );
  }

  @override
  void initState() {
    super.initState();
    if (_team.text.isEmpty) unawaited(_offer(again: false));
  }

  Future<void> _offer({required bool again}) async {
    final started = DateTime.now();
    final asked = ++_asked;
    final person = _name.text;
    void show(String name, String source) {
      if (!mounted || asked != _asked) return;
      if (_team.text.isNotEmpty && _team.text != _offered.lastOrNull) return;
      _offered.add(name);
      setState(() {
        _team.text = name;
        _teamError = null;
      });
      Telemetry.event('client.team_name.suggested', {
        'source': source,
        'ms': DateTime.now().difference(started).inMilliseconds,
        'regenerated': again,
      });
    }

    // One of the app's own at once, so the field is never empty.
    if (!again) {
      show(NameIdeas.team(person, _offered.length), 'local');
    }
    final found = await widget.session.suggestTeam(person, _offered);
    if (found != null && !_offered.contains(found)) {
      show(found, 'server');
    } else if (again) {
      show(NameIdeas.team(person, _offered.length, not: _offered), 'local');
    }
  }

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
    final page = StepPage(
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
        KeyedSubtree(
          key: _avatar,
          child: Center(
            child: LiveAvatar(
              session.character,
              // A new photo in the same file is a new picture.
              photo: switch (session.photo) {
                final file? => MemoryImage(file.readAsBytesSync()),
                null => null,
              },
              id: 'you.photo',
              onTap: session.pickPhoto == null ? null : _choose,
            ),
          ),
        ),
        if (session.pickPhoto != null)
          Center(
            child: TextLink(
              'Choose a photo',
              id: 'you.choose_photo',
              onTap: _choose,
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
          trailing: AnimatedRotation(
            turns: _turns,
            duration: Motion.unless(
              MediaQuery.disableAnimationsOf(context),
              Motion.week,
            ),
            curve: Motion.arrive,
            child: RoundButton(
              GameIcon.again,
              id: 'you.team_again',
              label: 'Another team name',
              color: Ink.clear,
              ink: Ink.soft,
              onTap: () {
                setState(() => _turns++);
                // The button asks for a new one over any text.
                _offered.add(_team.text);
                unawaited(_offer(again: true));
              },
            ),
          ),
          error:
              _teamError ??
              switch (session.failure) {
                final failure? => failure.userMessage,
                null => null,
              },
          onChanged: (_) => setState(() => _teamError = null),
          onSubmitted: (_) => _continue(),
        ),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        page,
        if (_choosing)
          PhotoPage(
            padding: widget.padding,
            library: session.library,
            pickSystem: session.pickPhoto == null
                ? null
                : session.pickSystemPhoto,
            landing: _landing,
            onUse: (jpeg, source) =>
                unawaited(session.setPhoto(jpeg, source: source)),
            onClose: () => setState(() => _choosing = false),
            cropper: widget.cropper ?? PhotoPage.offFrame,
          ),
      ],
    );
  }
}
