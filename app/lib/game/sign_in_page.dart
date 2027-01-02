import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import 'backend/session.dart';
import 'design/design.dart';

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
    below: !Session.testAccountBuild || session.testAccount == null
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
