import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import 'feel_blocks.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_poster.dart';
import 'feel_scenes_a.dart';
import 'feel_scenes_b.dart';

/// The four screens that every look direction is shown on.
enum FeelBoard {
  welcome('Welcome'),
  draft('Pick a city'),
  celebration('You have 8 cities'),
  week('This week');

  const FeelBoard(this.title);

  final String title;
}

/// The sample that the lab's boards and moments show: one draft and one
/// week of the sample league.
abstract final class FeelSample {
  static const mine = [
    'Buffalo',
    'Seattle',
    'Portland',
    'Salt Lake City',
    'Atlanta',
    'Boston',
    'Minneapolis',
    'Denver',
  ];

  /// A city that is left in the draft, its best weather, and what it
  /// usually scores in a week.
  static const left = [
    ('Salt Lake City', 'SNOW', 11),
    ('Atlanta', 'RAIN', 11),
    ('Boston', 'RAIN', 9),
    ('New Orleans', 'RAIN', 8),
    ('Fargo', 'SNOW', 8),
    ('Minneapolis', 'SNOW', 6),
    ('Chicago', 'RAIN', 4),
  ];

  /// My city, its points, the place's weather, their points, their city.
  static const games = [
    ('Buffalo', 36.5, 'SNOW', 0.5, 'Cleveland'),
    ('New Orleans', 27.0, 'RAIN', 16.0, 'Portland'),
    ('Chicago', 19.4, 'TEMP', 14.4, 'Kansas City'),
    ('Seattle', 15.0, 'RAIN', 11.0, 'Orlando'),
    ('Phoenix', 7.0, 'TEMP', 19.2, 'Sioux Falls'),
  ];

  static const them = 'Dew Point Dynasty';
}

/// One of the four boards in one look. Real widgets with real presses:
/// the buttons go down, and nothing behind them changes.
class FeelBoardView extends StatelessWidget {
  const FeelBoardView({super.key, required this.look, required this.board});

  final FeelLook look;
  final FeelBoard board;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    if (look.layout == FeelLayout.blocks) {
      return blocksBoard(look, board, inset);
    }
    if (look.layout == FeelLayout.poster) {
      return posterBoard(look, board, inset);
    }
    // A board is a frame of the look's own moment: one drawing of each
    // screen, for the still and for the film.
    return LayoutBuilder(
      builder: (context, box) {
        MomentFrame at(double ms) =>
            MomentFrame(ms: ms, look: look, size: box.biggest, inset: inset);
        return switch (board) {
          FeelBoard.welcome => sceneLaunch(at(9000)),
          FeelBoard.draft => feelDraftBoard(
            at(0),
            title: 'Your turn',
            mine: true,
            picks: 3,
            rows: FeelSample.left,
            picked: 0,
            action: FeelButton(
              'Pick Salt Lake City',
              look: look,
              onTap: _nothing,
            ),
          ),
          FeelBoard.celebration => sceneEight(at(9000)),
          FeelBoard.week => feelWeekStill(at(0)),
        };
      },
    );
  }

  static void _nothing() {}
}

/// A city that can be picked: its toy on a stand, its name, its best
/// weather, and what it usually scores. Picked, the row lifts out of the
/// list in the accent.
class FeelCityRow extends StatelessWidget {
  const FeelCityRow({
    super.key,
    required this.look,
    required this.city,
    required this.tag,
    required this.usual,
    this.picked = false,
  });

  final FeelLook look;
  final String city, tag;
  final int usual;
  final bool picked;

  @override
  Widget build(BuildContext context) => FeelPanel(
    look: look,
    well: !picked,
    tint: picked
        ? Color.alphaBlend(look.accent.withValues(alpha: 0.26), look.plate)
        : null,
    padding: const EdgeInsets.fromLTRB(8, 5, 14, 5),
    child: Row(
      children: [
        CityToy(city, size: 44),
        const SizedBox(width: 10),
        Expanded(child: Text(city, style: FeelType.name(look))),
        FeelTag(tag, look: look),
        SizedBox(
          width: 40,
          child: Text(
            '$usual',
            textAlign: TextAlign.end,
            style: FeelType.number(look, 18),
          ),
        ),
      ],
    ),
  );
}

/// My cities as toys that stand side by side in a tray.
class FeelShelf extends StatelessWidget {
  const FeelShelf({
    super.key,
    required this.look,
    required this.cities,
    this.toy,
  });

  final FeelLook look;
  final List<String> cities;

  /// Wraps the toy at an index: a moment moves each toy by itself.
  final Widget Function(int index, Widget toy)? toy;

  @override
  Widget build(BuildContext context) => FeelPanel(
    look: look,
    well: true,
    padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final (i, city) in cities.indexed)
          switch (CityToy(city, size: 38)) {
            final plain => toy == null ? plain : toy!(i, plain),
          },
      ],
    ),
  );
}

/// The two scores of a week, who leads, and the share of the points as a
/// thick bar in a tray.
class FeelScore extends StatelessWidget {
  const FeelScore({
    super.key,
    required this.look,
    required this.mine,
    required this.theirs,
    this.bump = 0,
  });

  final FeelLook look;
  final double mine, theirs;

  /// 0 to 1: how much bigger my score is right now, as a point lands.
  final double bump;

  @override
  Widget build(BuildContext context) {
    final lead = mine - theirs;
    final share = mine + theirs == 0 ? 0.5 : mine / (mine + theirs);
    // The sticker's plate is white: its ink is the outline's.
    final sticker = look.depth == FeelDepth.sticker;
    final ink = sticker ? look.outline : look.ink;
    final soft = sticker ? look.well.withValues(alpha: 0.7) : look.soft;
    return FeelPanel(
      look: look,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'You',
                  style: FeelType.small(
                    look,
                  ).copyWith(color: sticker ? look.accentLip : look.accentTop),
                ),
              ),
              FeelTag('WEEK 4', look: look, color: look.second),
              Expanded(
                child: Text(
                  FeelSample.them,
                  textAlign: TextAlign.end,
                  style: FeelType.small(look).copyWith(color: soft),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Transform.scale(
                scale: 1 + 0.18 * bump,
                alignment: Alignment.centerLeft,
                child: Text(
                  mine.toStringAsFixed(1),
                  style: FeelType.number(look, 34).copyWith(
                    color: Color.lerp(
                      ink,
                      sticker ? look.rewardLip : look.reward,
                      bump,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: FeelTag(
                    '${lead >= 0 ? '+' : '−'}${lead.abs().toStringAsFixed(1)}',
                    look: look,
                    color: lead >= 0 ? look.accent : soft,
                  ),
                ),
              ),
              Text(
                theirs.toStringAsFixed(1),
                style: FeelType.number(look, 34).copyWith(color: soft),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FeelPanel(
            look: look,
            well: true,
            radius: 8,
            padding: const EdgeInsets.all(3),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: share,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: look.accent,
                    borderRadius: BorderRadius.circular(5),
                    border: Border(
                      top: BorderSide(color: look.accentTop, width: 2),
                    ),
                  ),
                  child: const SizedBox(height: 8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// My city and theirs in one place of the lineup, with the two toys.
class FeelGameRow extends StatelessWidget {
  const FeelGameRow({
    super.key,
    required this.look,
    required this.game,
    this.away = 0,
  });

  final FeelLook look;
  final (String, double, String, double, String) game;

  /// 0 to 1: my toy is away from its row, on a stage.
  final double away;

  @override
  Widget build(BuildContext context) {
    final (mine, my, tag, their, theirs) = game;
    final ahead = my >= their;
    return FeelPanel(
      look: look,
      well: true,
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      child: Row(
        children: [
          Opacity(opacity: 1 - away, child: CityToy(mine, size: 32)),
          const SizedBox(width: 6),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                mine,
                style: FeelType.name(look).copyWith(fontSize: 14),
              ),
            ),
          ),
          Text(
            my.toStringAsFixed(1),
            style: FeelType.number(
              look,
              17,
            ).copyWith(color: ahead ? look.accentTop : look.soft),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FeelTag(tag, look: look),
          ),
          Text(
            their.toStringAsFixed(1),
            style: FeelType.number(
              look,
              17,
            ).copyWith(color: ahead ? look.soft : look.ink),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                theirs,
                style: FeelType.name(look)
                    .copyWith(color: look.soft, fontSize: 14),
              ),
            ),
          ),
          const SizedBox(width: 6),
          CityToy(theirs, size: 32),
        ],
      ),
    );
  }
}

/// The three tabs. The open one is a raised key in the accent.
class FeelTabs extends StatelessWidget {
  const FeelTabs({super.key, required this.look, required this.bottom});

  final FeelLook look;
  final double bottom;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: look.depth == FeelDepth.glow ? const Color(0xe6070b14) : look.ground,
    child: Padding(
      padding: EdgeInsets.fromLTRB(12, 4, 12, bottom > 0 ? bottom - 8 : 8),
      child: Row(
        children: [
          for (final (i, (icon, text)) in const [
            (GameIcon.week, 'This week'),
            (GameIcon.cities, 'My cities'),
            (GameIcon.league, 'League'),
          ].indexed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: i == 0
                    ? FeelPanel(
                        look: look,
                        tint: Color.alphaBlend(
                          look.accent.withValues(alpha: 0.22),
                          look.plate,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: _tab(icon, text, look.accentTop),
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: _tab(icon, text, look.soft),
                      ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _tab(GameIcon icon, String text, Color color) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      GameIconView(icon, color: color),
      const SizedBox(height: 2),
      Text(text, style: FeelType.small(look).copyWith(color: color)),
    ],
  );
}
