import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import 'backend/api.dart';
import 'backend/session.dart';
import 'design/design.dart';
import 'draft.dart';
import 'join_league_page.dart';
import 'lobby_page.dart';
import 'onboarding_intro.dart';
import 'sign_in_page.dart';
import 'start_league_page.dart';
import 'you_page.dart';

export 'join_league_page.dart';
export 'lobby_page.dart';
export 'onboarding_intro.dart';
export 'sign_in_page.dart';
export 'start_league_page.dart';
export 'you_page.dart';

/// The way into a league, one page for each stage of the [Session]: the
/// welcome over the live globe, the rules, sign-in, the person's name,
/// start or join, the wait for the teams, and the draft.
///
/// The pages are one flow ([StepFlow]): the ground, Back, the progress
/// and the action stay from page to page, and the globe goes with them,
/// down behind the ground and up again.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.session,
    this.cast,
    this.globe,
    this.share,
  });

  final Session session;

  /// The globe's cast: the mascot, the gauges and the characters as 3D
  /// models. Null where there is no globe, as in a test.
  final GlobeCast? cast;

  /// The globe's place and its weather, for the first pages.
  final GlobeStage? globe;

  /// Opens the system's share sheet with a line of text.
  final ValueChanged<String>? share;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with SingleTickerProviderStateMixin {
  // Where the globe's upper edge is, as a share of the screen's height.
  late final AnimationController _lower = AnimationController.unbounded(
    vsync: this,
  )..addListener(() => widget.globe?.edge(_lower.value));
  Stage? _stage;

  Session get session => widget.session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _place();
  }

  @override
  void didUpdateWidget(OnboardingPage old) {
    super.didUpdateWidget(old);
    _place();
  }

  // Where the globe is for a page: at home on the welcome, a horizon over
  // the sheet of the rules, and out of sight behind every other page, so
  // that a window in one shows space.
  double _home(Stage stage) {
    final screen = MediaQuery.sizeOf(context);
    final inset = MediaQuery.paddingOf(context);
    return switch (stage) {
      Stage.loading ||
      Stage.stalled ||
      Stage.welcome ||
      // The lobby is a place over the globe, like the welcome.
      Stage.lobby ||
      Stage.playing => GlobeStage.top,
      Stage.rules =>
        (screen.height -
                RulesPage.sheet(EdgeInsets.only(bottom: inset.bottom)) -
                RulesPage.horizon(screen.height)) /
            screen.height,
      _ => GlobeStage.away,
    };
  }

  void _place() {
    final stage = session.stage, to = _home(stage);
    final first = _stage == null, same = stage == _stage;
    _stage = stage;
    if (same && _lower.isAnimating) return;
    if (first || same || MediaQuery.disableAnimationsOf(context)) {
      _lower.value = to;
    } else {
      unawaited(
        _lower.animateWith(
          SpringSimulation(
            Motion.flow,
            _lower.value,
            to,
            _lower.velocity,
            tolerance: const Tolerance(velocity: 0.01),
          ),
        ),
      );
    }
    // The app turns the globe home at each new page, which takes the
    // globe back up: say again where it is, after that.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.globe?.edge(_lower.value);
    });
  }

  @override
  void dispose() {
    _lower.dispose();
    widget.globe?.edge(null);
    super.dispose();
  }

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
      child: CastScope(
        cast: widget.cast,
        child: ScrollWatch(id: 'step.list', child: _pages(padding)),
      ),
    );
  }

  // The pages in the order of the way in: a page that is further on
  // comes in from the right.
  static const _order = {
    Stage.loading: 0,
    Stage.stalled: 0,
    Stage.welcome: 0,
    Stage.rules: 1,
    Stage.signIn: 2,
    Stage.you: 3,
    Stage.start: 4,
    Stage.join: 4,
    Stage.lobby: 5,
    Stage.draft: 6,
    Stage.playing: 7,
  };

  Widget _pages(EdgeInsets padding) => StepFlow(
    page: session.stage,
    order: _order[session.stage]!,
    child: switch (session.stage) {
      Stage.loading || Stage.playing => const SizedBox.expand(),
      Stage.stalled => StalledPage(session: session, padding: padding),
      Stage.welcome => WelcomePage(
        session: session,
        padding: padding,
        globe: widget.globe,
      ),
      Stage.rules => RulesPage(session: session, padding: padding),
      Stage.signIn => SignInPage(session: session, padding: padding),
      Stage.you => YouPage(session: session, padding: padding),
      Stage.start => StartLeaguePage(session: session, padding: padding),
      Stage.join => JoinLeaguePage(session: session, padding: padding),
      Stage.lobby => LobbyPage(
        session: session,
        padding: padding,
        share: widget.share,
      ),
      Stage.draft => LeagueDraftPage(session: session, padding: padding),
    },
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
