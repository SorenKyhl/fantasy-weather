import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import 'backend/api.dart';
import 'backend/session.dart';
import 'design/design.dart';
import 'draft.dart';
import 'model.dart';

/// The way into a league, one page for each stage of the [Session]: the
/// welcome over the live globe, the rules, sign-in, the person's name,
/// start or join, the wait for the teams, and the draft.
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({
    super.key,
    required this.session,
    this.cast,
    this.share,
  });

  final Session session;

  /// The globe's cast: the mascot as a 3D model over the live globe. Null
  /// where there is no globe, as in a test.
  final GlobeCast? cast;

  /// Opens the system's share sheet with a line of text.
  final ValueChanged<String>? share;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    final padding = EdgeInsets.only(
      top: Space.top(inset.top),
      bottom: inset.bottom,
    );
    // A step that has a Back takes the system's Back too (Android): one
    // step back, not out of the app.
    final step = const {
      Stage.rules,
      Stage.signIn,
      Stage.you,
      Stage.start,
      Stage.join,
    }.contains(session.stage);
    // On a page with no step back, the system's Back leaves the app. The
    // app takes it all the same, so that it leaves a record first.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        Telemetry.tap('system.back', {'closed': step ? 'step' : 'app'});
        if (step) return session.back();
        unawaited(SystemNavigator.pop());
      },
      child: ScrollWatch(id: 'step.list', child: _pages(padding, context)),
    );
  }

  Widget _pages(EdgeInsets padding, BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.unless(
        MediaQuery.disableAnimationsOf(context),
        Motion.quick,
      ),
      child: KeyedSubtree(
        key: ValueKey(session.stage),
        child: switch (session.stage) {
          Stage.loading || Stage.playing => const SizedBox.expand(),
          Stage.stalled => StalledPage(session: session, padding: padding),
          Stage.welcome => WelcomePage(
            session: session,
            padding: padding,
            cast: cast,
          ),
          Stage.rules => RulesPage(session: session, padding: padding),
          Stage.signIn => SignInPage(session: session, padding: padding),
          Stage.you => YouPage(session: session, padding: padding),
          Stage.start => StartLeaguePage(session: session, padding: padding),
          Stage.join => JoinLeaguePage(session: session, padding: padding),
          Stage.lobby => LobbyPage(
            session: session,
            padding: padding,
            share: share,
          ),
          Stage.draft => LeagueDraftPage(session: session, padding: padding),
        },
      ),
    );
  }
}

/// The first screen: the live globe, the mascot, and three ways on.
class WelcomePage extends StatelessWidget {
  const WelcomePage({
    super.key,
    required this.session,
    required this.padding,
    this.cast,
  });

  final Session session;
  final EdgeInsets padding;
  final GlobeCast? cast;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final (city, slot) in const [
              ('Buffalo', Slot.snow),
              ('Seattle', Slot.rain),
              ('Phoenix', Slot.temperature),
            ])
              Column(
                children: [
                  CityToy(city, size: Sizes.toy),
                  const Gap.h(Space.s4),
                  SlotTag(slot),
                ],
              ),
          ],
        ),
        LiveMascot(cast: cast, clip: CastClip.welcome),
        SheetSurface(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              Space.s24,
              Space.s24,
              Space.s24,
              padding.bottom + Space.s8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Headline(['Draft cities.', 'Play the', 'weather.']),
                const Gap.h(Space.s12),
                Text(
                  'Real snow, rain and temperature score points.',
                  style: Txt.body.tint(Ink.soft),
                ),
                const Gap.h(Space.s20),
                PillButton(
                  'Start a league',
                  id: 'welcome.start',
                  onTap: () => session.want(Goal.start),
                ),
                const Gap.h(Space.s10),
                PillButton(
                  'I have an invite code',
                  id: 'welcome.join',
                  primary: false,
                  onTap: () => session.want(Goal.join),
                ),
                Center(
                  child: TextLink(
                    'Look around first',
                    id: 'welcome.look_around',
                    onTap: session.lookAround,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One time, when the draft ends: the mascot cheers over the globe, the
/// eight cities stand in a row, and one button goes to the lineup.
class DraftDonePage extends StatelessWidget {
  const DraftDonePage({
    super.key,
    required this.cities,
    required this.deadline,
    required this.onChoose,
    this.cast,
  });

  /// My eight cities, by name.
  final List<String> cities;

  /// "Mon 12 PM".
  final String deadline;
  final VoidCallback onChoose;
  final GlobeCast? cast;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Spacer(),
      LiveMascot(cast: cast, clip: CastClip.landing),
      SheetSurface(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Space.s24,
            Space.s24,
            Space.s24,
            MediaQuery.paddingOf(context).bottom + Space.s16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Headline(['You have', '${cities.length} cities.'], center: true),
              const Gap.h(Space.s14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final city in cities) CityToy(city, size: Space.s36),
                ],
              ),
              const Gap.h(Space.s14),
              Text(
                'Choose the 7 that count by $deadline.',
                textAlign: TextAlign.center,
                style: Txt.body.tint(Ink.soft),
              ),
              const Gap.h(Space.s20),
              PillButton(
                'Choose my 7',
                id: 'draft_done.choose',
                onTap: onChoose,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// The first start found no connection: one line, and one way on.
class StalledPage extends StatelessWidget {
  const StalledPage({super.key, required this.session, required this.padding});

  final Session session;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => StepPage(
    padding: padding,
    action: PillButton('Try again', id: 'stalled.retry', onTap: session.begin),
    children: [
      const Center(child: CastArt(CastModel.mascot, size: Sizes.mascot)),
      const Gap.h(Space.s16),
      Text(
        ApiClient.noAnswer,
        textAlign: TextAlign.center,
        style: Txt.body.tint(Ink.soft),
      ),
    ],
  );
}

/// How weather makes points: the three rates, and the shape of a season.
class RulesPage extends StatelessWidget {
  const RulesPage({super.key, required this.session, required this.padding});

  final Session session;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => StepPage(
    padding: padding,
    onBack: session.back,
    step: 1,
    action: PillButton('Continue', id: 'rules.continue', onTap: session.next),
    children: [
      const Headline(['Weather', 'makes points.']),
      const Gap.h(Space.s20),
      const RuleCard(
        metric: Metric.snow,
        amount: '0.2 in',
        worth: 'is 1 point',
      ),
      const Gap.h(Space.s10),
      const RuleCard(
        metric: Metric.rain,
        amount: '0.1 in',
        worth: 'is 1 point',
      ),
      const Gap.h(Space.s10),
      const RuleCard(
        metric: Metric.temperature,
        amount: '0.5°F',
        worth: 'from normal is 1 point',
      ),
      const Gap.h(Space.s20),
      Text(
        'You own 8 cities. 7 count each week, 1 sits out.\n'
        'Play one team a week, for 7 weeks.',
        textAlign: TextAlign.center,
        style: Txt.body.tint(Ink.soft),
      ),
    ],
  );
}

/// Sign in, asked only when the person starts or joins a league.
class SignInPage extends StatelessWidget {
  const SignInPage({super.key, required this.session, required this.padding});

  final Session session;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => StepPage(
    padding: padding,
    onBack: session.back,
    step: 2,
    action: PillButton(
      'Continue with Google',
      id: 'sign_in.google',
      onTap: session.busy ? null : session.google,
    ),
    below: session.testAccount == null
        ? TextLink(
            'Look around the sample league',
            id: 'sign_in.look_around',
            onTap: session.lookAround,
          )
        // A dev build, while Google sign-in is not turned on there.
        : TextLink(
            'Use the test account',
            id: 'sign_in.test_account',
            onTap: session.busy ? null : session.useTestAccount,
          ),
    children: [
      const Center(child: CastArt(CastModel.mascot, size: Sizes.mascot)),
      const Gap.h(Space.s16),
      const Headline(['Sign in,', 'play with', 'friends.'], center: true),
      const Gap.h(Space.s12),
      Text(
        'You only need an account to start or join a league.',
        textAlign: TextAlign.center,
        style: Txt.body.tint(Ink.soft),
      ),
      if (session.failure case final failure?) ...[
        const Gap.h(Space.s16),
        NoticeLine('${failure.userMessage} ${failure.ref}'),
      ],
    ],
  );
}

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
      _refused('you.name', _name.text, _nameError);
      _refused('you.team', _team.text, _teamError);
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
    _refused('start.league_name', _name.text, _error);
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
    _refused('join.code', _code.text, _error);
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
  bool _copied = false;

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
            'You are the only team. The league and its invite code go '
            'with you. You can’t undo this.',
            style: Txt.body.tint(Ink.soft),
          ),
          if (session.failure case final failure?) ...[
            const Gap.h(Space.s16),
            NoticeLine('${failure.userMessage} ${failure.ref}'),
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
                    : 'Waiting for $open more ${open == 1 ? 'team' : 'teams'}',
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
                  : 'Waiting for $open more ${open == 1 ? 'team' : 'teams'}',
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
        const Gap.h(Space.s20),
        GroupTitle('Teams', '${session.teams.length} of ${session.size}'),
        const Gap.h(Space.s8),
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
        ),
        const Gap.h(Space.s20),
        CodeCard(
          code: session.inviteCode,
          copied: _copied,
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
            setState(() => _copied = true);
          },
        ),
        if (session.failure case final failure?) ...[
          const Gap.h(Space.s16),
          NoticeLine('${failure.userMessage} ${failure.ref}'),
        ],
      ],
    );
  }
}

// A form refused what the person typed, before any call: one record with
// the field and the reason, never the text.
void _refused(String field, String text, String? error) {
  if (error == null) return;
  Telemetry.event('client.form.refused', {
    'field': field,
    'reason': text.trim().isEmpty ? 'empty' : 'too_long',
    'length': text.trim().length,
  });
}
