import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import 'backend/api.dart';
import 'backend/session.dart';
import 'design/design.dart';
import 'draft.dart';
import 'join_league_page.dart';
import 'lobby_page.dart';
import 'model.dart';
import 'sign_in_page.dart';
import 'start_league_page.dart';
import 'you_page.dart';

export 'join_league_page.dart';
export 'lobby_page.dart';
export 'sign_in_page.dart';
export 'start_league_page.dart';
export 'you_page.dart';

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
        // Room for the mascot's entrance over its head.
        SizedBox(
          height: Sizes.mascot - Sizes.take(MediaQuery.sizeOf(context).width),
        ),
        LiveMascot(
          cast: cast,
          clip: CastClip.welcome,
          cue: Cues.enter,
          size: Sizes.take(MediaQuery.sizeOf(context).width),
        ),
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
