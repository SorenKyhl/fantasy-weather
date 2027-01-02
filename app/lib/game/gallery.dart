import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import 'design/design.dart';
import 'format.dart';
import 'game_controller.dart';
import 'model.dart';
import 'photos.dart';
import 'week_picker.dart';

/// One component in one state, as the gallery and its golden test show it.
class GalleryEntry {
  const GalleryEntry(this.component, this.state, this.build);

  final String component, state;
  final Widget Function(League league) build;

  /// The name of its golden file.
  String get file =>
      '$component-$state'.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-');
}

void _none() {}

// Every example control has the one name: none of them does anything.
const _id = 'gallery.example';

void _score(bool mine, Rect number) {}
void _city(String _) {}
void _metric(Metric? _) {}
void _tab(GameTab _) {}
void _pickWeek(int _) {}
void _pair(int _, Rect _) {}
void _week(int _) {}

/// Parts side by side, each at its own size as in a row of a screen.
Widget _row(List<Widget> children) => Wrap(
  spacing: Space.s8,
  runSpacing: Space.s8,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: [for (final child in children) UnconstrainedBox(child: child)],
);

Widget _tall(double height, Widget child) =>
    SizedBox(height: height, child: child);

/// The score bar with the week chip. Its text is teal in a past week.
GalleryEntry _scoreBar(
  String state,
  double mine,
  double theirs, {
  String opponent = 'Dew Point Dynasty',
  int? past,
  bool? winner,
  (double, double)? pair,
}) => GalleryEntry(
  'ScoreBar',
  state,
  (_) => ScoreBar(
    mine: mine,
    theirs: theirs,
    opponent: opponent,
    onTapScores: past == null ? _score : null,
    winner: winner,
    pair: pair,
    center: ChipButton(
      'Week ${past ?? 4}',
      label: 'Week ${past ?? 4}, choose a week',
      menu: true,
      accent: past != null,
      id: _id,
      onTap: _none,
    ),
  ),
);

/// Every component of the design system in every state. The reference that
/// a person compares with the design, and that the golden tests hold.
final galleryEntries = <GalleryEntry>[
  GalleryEntry(
    'SlotTag',
    'every place',
    (_) => _row([
      for (final slot in Slot.values) SlotTag(slot),
      const SlotTag(Slot.flex, short: true),
      const SlotTag(Slot.rain, large: true),
    ]),
  ),
  GalleryEntry(
    'TagPill',
    'three sizes',
    (_) => _row(const [
      TagPill('You', fill: Ink.accent, size: TagSize.tiny),
      TagPill('Snow', fill: Ink.accent),
      TagPill(
        'Free',
        fill: Ink.accentWash,
        ink: Ink.accentBright,
        size: TagSize.large,
      ),
    ]),
  ),
  GalleryEntry(
    'CapsPill',
    'plain and accent',
    (_) =>
        _row(const [CapsPill('Week 4'), CapsPill('Pick 3 of 8', accent: true)]),
  ),
  GalleryEntry(
    'PillButton',
    'primary',
    (_) => const PillButton('Choose next week’s cities', id: _id, onTap: _none),
  ),
  GalleryEntry(
    'PillButton',
    'slate and small',
    (_) => _row(const [
      PillButton('Cancel', primary: false, id: _id, onTap: _none),
      PillButton('Use it', height: Sizes.bannerButton, id: _id, onTap: _none),
      PillButton(
        'Undo',
        primary: false,
        height: Sizes.bannerButton,
        id: _id,
        onTap: _none,
      ),
    ]),
  ),
  GalleryEntry(
    'RoundButton',
    'back, add',
    (_) => _row(const [
      RoundButton(GameIcon.back, label: 'Back', id: _id, onTap: _none),
      RoundButton(
        GameIcon.plus,
        label: 'Swap in',
        color: Ink.accent,
        ink: Ink.bar,
        id: _id,
        onTap: _none,
      ),
    ]),
  ),
  GalleryEntry(
    'GameIconView',
    'every icon',
    (_) => _row([
      for (final icon in GameIcon.values) GameIconView(icon, color: Ink.text),
    ]),
  ),
  GalleryEntry(
    'LinkRow',
    'one row',
    (_) => const LinkRow(
      id: _id,
      label: 'How to play',
      onTap: _none,
      child: Text('How to play', style: Txt.body),
    ),
  ),
  GalleryEntry(
    'ColumnLabel',
    'one label',
    (_) => const ColumnLabel('Projected'),
  ),
  GalleryEntry(
    'GroupTitle',
    'with and without a column',
    (_) => const Column(
      children: [
        GroupTitle('Counts next week (7)', 'Projected'),
        GroupTitle('Sits out (1)', null),
      ],
    ),
  ),
  const GalleryEntry('LeagueTitle', 'the league', LeagueTitle.new),
  GalleryEntry(
    'ScreenTitle',
    'with a deadline, saved',
    (_) => const ScreenTitle(
      'Next week',
      note: 'Choose by Mon 12 PM',
      saved: true,
    ),
  ),
  GalleryEntry(
    'TitleRow',
    'my turn',
    (_) => const TitleRow(
      'Your turn',
      trailing: CapsPill('Pick 3 of 8', accent: true),
    ),
  ),
  GalleryEntry(
    'TitleRow',
    'another team',
    (_) => const TitleRow('Squall Line is picking…', quiet: true),
  ),
  GalleryEntry(
    'ChipButton',
    'the week in play, and a week that ended',
    (_) => _row(const [
      ChipButton(
        'Week 4',
        label: 'Week 4, choose a week',
        menu: true,
        id: _id,
        onTap: _none,
      ),
      ChipButton(
        'Week 3',
        label: 'Week 3, choose a week',
        menu: true,
        accent: true,
        id: _id,
        onTap: _none,
      ),
    ]),
  ),
  GalleryEntry(
    'WeekMenu',
    'the week in play chosen',
    (league) => Align(
      alignment: Alignment.centerRight,
      child: WeekMenu(
        entries: weekEntries(league, league.week),
        onSelected: _week,
      ),
    ),
  ),
  GalleryEntry(
    'CountText',
    'a score',
    (_) => _row([const CountText(106.9, style: Txt.numScore)]),
  ),
  GalleryEntry('Grabber', 'one handle', (_) => const Grabber()),
  _scoreBar('ahead', 106.9, 104.6),
  _scoreBar('behind', 98.2, 104.6),
  _scoreBar('tied on Monday', 0, 0),
  _scoreBar('a pair: each city’s share glows', 106.9, 104.6, pair: (36.5, 0.5)),
  _scoreBar('a pair, far behind', 61.8, 142.3, pair: (7, 19.2)),
  _scoreBar(
    'a past week that I won',
    51,
    42.9,
    opponent: 'Jet Streamers',
    past: 3,
    winner: true,
  ),
  _scoreBar(
    'a long name in a past week that they won',
    62.2,
    86.1,
    past: 2,
    winner: false,
  ),
  GalleryEntry(
    'Crowned',
    'on each corner, and off',
    (_) => _row(const [
      Crowned(on: true, end: true, child: Text('51.0', style: Txt.numResult)),
      Crowned(on: true, end: false, child: Text('86.1', style: Txt.numResult)),
      Crowned(on: false, end: true, child: Text('42.9', style: Txt.numResult)),
    ]),
  ),
  GalleryEntry(
    'GuessCard',
    'the caret under my score',
    (league) => GuessCard(league, caret: Space.s36),
  ),
  GalleryEntry(
    'GuessCard',
    'the caret under their score',
    (league) => LayoutBuilder(
      builder: (context, box) =>
          GuessCard(league, caret: box.maxWidth - Space.s36),
    ),
  ),
  GalleryEntry(
    'ShareBar',
    'ahead',
    (_) => const ShareBar(mine: 106.9, theirs: 60),
  ),
  GalleryEntry(
    'Tap',
    'a target that gets smaller under a finger',
    (_) => _row(const [
      Tap(id: _id, onTap: _none, press: true, child: CapsPill('Tap')),
      Pressed(down: true, child: CapsPill('Under a finger')),
    ]),
  ),
  GalleryEntry(
    'Drag',
    'a part that a finger drags, one under a system control, a list',
    (_) => _row([
      const Drag(id: _id, child: CapsPill('Drag')),
      const Finger(under: CapsPill('Finger'), over: SizedBox.shrink()),
      const ScrollWatch(id: _id, child: CapsPill('ScrollWatch')),
      const TouchWatch(id: _id, onTouch: _none, child: CapsPill('TouchWatch')),
    ]),
  ),
  GalleryEntry(
    'MomentStage',
    'a moment has the screen: the page is gone, its headline stands',
    (_) => const SizedBox(
      height: Sizes.mascot,
      child: MomentStage(
        lines: ['Your turn'],
        top: Cues.centreTop,
        onSkip: _none,
        child: CapsPill('The page'),
      ),
    ),
  ),
  GalleryEntry(
    'LiveToy',
    'its picture, where no globe is',
    (_) => _row(const [
      LiveToy('Buffalo', cast: null, cue: Cues.lineUp, size: Sizes.lineToy),
      LiveToy('Seattle', cast: null, cue: Cues.lineUp, size: Sizes.lineToy),
    ]),
  ),
  GalleryEntry(
    'Appear',
    'a line that has come',
    (_) => const Appear(
      child: NoticeLine(key: ValueKey('notice'), 'Miami can’t score snow'),
    ),
  ),
  for (final (state, at) in const [
    ('behind a win at 176 ms', 176 / 684),
    ('behind a win at 400 ms', 400 / 684),
    ('at rest', 1.0),
  ])
    GalleryEntry(
      'WaveReveal',
      state,
      (_) => SizedBox(
        height: Sizes.waveHeight,
        child: Stack(
          children: [
            Positioned.fill(child: WaveReveal(play: false, at: at)),
            Positioned(
              left: Space.s24,
              top: Sizes.waveAbove,
              child: Text('You won.', style: Txt.result.tint(Ink.accentBright)),
            ),
          ],
        ),
      ),
    ),
  GalleryEntry(
    'SystemMenu',
    'where the system has no menu',
    (league) => const SystemMenu(
      system: false,
      label: 'Week 4, choose a week',
      entries: <MenuEntry>[],
      onSelected: _pickWeek,
      child: ChipButton(
        'Week 4',
        label: 'Week 4',
        menu: true,
        id: _id,
        onTap: _none,
      ),
    ),
  ),
  GalleryEntry(
    'WeekRow',
    'ahead, behind, any weather',
    (league) => Column(
      children: [
        for (final (i, (mine, theirs)) in [
          league.rows[0],
          league.rows[4],
          league.rows[5],
        ].indexed)
          WeekRow(
            mine: mine,
            theirs: theirs,
            started: true,
            first: i == 0,
            onCity: _city,
          ),
      ],
    ),
  ),
  GalleryEntry(
    'WeekRow',
    'before the first report',
    (league) => WeekRow(
      mine: league.rows[0].$1,
      theirs: league.rows[0].$2,
      started: false,
      first: true,
      onCity: _city,
    ),
  ),
  GalleryEntry(
    'WeekRow',
    'the caption of a duel',
    (league) => WeekRow(
      mine: league.rows[0].$1,
      theirs: league.rows[0].$2,
      started: true,
      first: true,
      onCity: _city,
      onScores: _none,
    ),
  ),
  GalleryEntry(
    'WeekRows',
    'the tall height',
    (league) => _tall(
      WeekRows.tall,
      WeekRows(
        league: league,
        scroll: ScrollController(),
        physics: const ClampingScrollPhysics(),
        onCity: _city,
        onPair: _pair,
      ),
    ),
  ),
  GalleryEntry(
    'CityHead',
    'mine',
    (league) => CityHead(
      city: league.home.city('New Orleans')!,
      owner: null,
      score: 27,
      onTag: _none,
    ),
  ),
  GalleryEntry(
    'CityHead',
    'theirs',
    (league) => CityHead(
      city: league.away.city('Sioux Falls')!,
      owner: league.away.name,
      score: 19.2,
      onTag: _none,
    ),
  ),
  GalleryEntry(
    'CityHead',
    'no points yet',
    (league) => CityHead(
      city: league.home.city('New Orleans')!,
      owner: null,
      score: null,
      onTag: _none,
    ),
  ),
  GalleryEntry(
    'ReasonLine',
    'the reason and an explanation',
    (league) => Column(
      children: [
        const ReasonLine('2.67 in of rain, so 27.0 points.'),
        ReasonLine(explain(league, Slot.flex), quiet: true),
      ],
    ),
  ),
  GalleryEntry(
    'StatCells',
    'rain',
    (league) => StatCells(
      metric: Metric.rain,
      weather: league.home.city('New Orleans')!.weather(Metric.rain),
    ),
  ),
  GalleryEntry(
    'StatCells',
    'temp',
    (league) => StatCells(
      metric: Metric.temperature,
      weather: league.away.city('Sioux Falls')!.weather(Metric.temperature),
    ),
  ),
  GalleryEntry(
    'StatCells',
    'no normal to compare with',
    (_) => const StatCells(
      metric: Metric.snow,
      weather: Reading(actual: 0, normal: 0),
    ),
  ),
  GalleryEntry(
    'DayBar',
    'a reported day, a zero, no report',
    (_) => _row([
      for (final value in <double?>[2, 0, null])
        SizedBox(
          width: Space.s36,
          child: DayBar(value, most: 2, color: Ink.metric(Metric.rain)),
        ),
    ]),
  ),
  GalleryEntry(
    'DayBars',
    'no report yet',
    (_) =>
        const DayBars(metric: Metric.rain, daily: [], normal: null, today: 1),
  ),
  // Hold shows the value of the day under the finger.
  GalleryEntry(
    'DayBars',
    'a temperature day held',
    (_) => const Padding(
      padding: EdgeInsets.only(top: Space.s36),
      child: DayBars(
        metric: Metric.temperature,
        daily: [41.2, 47.3, 39.8, 35.1, 36, 44.4, null],
        normal: 41.2,
        today: 6,
        held: 1,
      ),
    ),
  ),
  GalleryEntry(
    'DayBars',
    'a day with no report held',
    (_) => const Padding(
      padding: EdgeInsets.only(top: Space.s36),
      child: DayBars(
        metric: Metric.rain,
        daily: [0, 2.65, 0.02, 0, 0, 0, null],
        normal: 0.63,
        today: 6,
        held: 6,
      ),
    ),
  ),
  GalleryEntry(
    'DayBars',
    'a bar, flat lines, a day with no report',
    (_) => const DayBars(
      metric: Metric.rain,
      daily: [0, 2.65, 0.02, 0, 0, 0, null],
      normal: 0.63,
      today: 6,
    ),
  ),
  GalleryEntry(
    'ValueRow',
    'the projected finish',
    (_) => const ValueRow(label: 'Projected', value: '28.3'),
  ),
  GalleryEntry(
    'ActionBanner',
    'best lineup',
    (_) => const ActionBanner(
      lead: 'Best lineup: ',
      text: 'Miami in, New Orleans out',
      action: 'Use it',
      id: _id,
      onTap: _none,
    ),
  ),
  GalleryEntry(
    'ActionBanner',
    'after a swap',
    (_) => const ActionBanner(
      text: 'Cheyenne in, New Orleans out',
      action: 'Undo',
      primary: false,
      id: _id,
      onTap: _none,
    ),
  ),
  GalleryEntry(
    'NoticeLine',
    'a refusal',
    (_) => const NoticeLine('Miami can’t score snow'),
  ),
  GalleryEntry(
    'CityRow',
    'counts, picked, sits out',
    (league) => Column(
      children: [
        for (final (name, slot, picked) in const [
          ('Buffalo', Slot.snow, false),
          ('Denver', Slot.snow, true),
          ('New Orleans', Slot.rain, false),
          ('Miami', Slot.bench, false),
        ])
          CityRow(
            name: name,
            slot: slot,
            hint: league.hint(name, slot),
            guess: league.guess(name, slot),
            picked: picked,
            onTap: _none,
          ),
      ],
    ),
  ),
  GalleryEntry(
    'FreeRow',
    'free, and held by a team',
    (_) => const Column(
      children: [
        FreeRow(
          name: 'Cheyenne',
          line: 'Big snow Wed–Fri',
          guess: 48,
          onAdd: _none,
        ),
        FreeRow(
          name: 'Birmingham',
          line: 'Free',
          guess: 5.6,
          mint: true,
          onAdd: _none,
        ),
        FreeRow(name: 'Bangor', line: 'Dew Point Dynasty', guess: 23),
      ],
    ),
  ),
  GalleryEntry(
    'FreeCityHead',
    'a free city',
    (_) => const FreeCityHead(name: 'Cheyenne', guess: '48.0'),
  ),
  GalleryEntry(
    'ChoiceRow',
    'chosen and not',
    (_) => const Column(
      children: [
        ChoiceRow(
          name: 'New Orleans',
          slot: Slot.rain,
          guess: 0,
          selected: true,
          onTap: _none,
        ),
        ChoiceRow(
          name: 'San Antonio',
          slot: Slot.flex,
          guess: 13,
          selected: false,
          onTap: _none,
        ),
      ],
    ),
  ),
  GalleryEntry(
    'SummaryCard',
    'last week',
    (_) => const SummaryCard(
      lead: 'Last week: ',
      text: 'You won ',
      number: '51.0–42.9',
      label: 'Last week: You won 51.0 to 42.9',
      onTap: _none,
    ),
  ),
  GalleryEntry(
    'TableHead',
    'over two rows',
    (league) => Column(
      children: [
        const TableHead(),
        for (final (i, row) in league.table.take(3).indexed)
          StandingRow(place: i + 1, row: row, you: row.id == league.you),
      ],
    ),
  ),
  GalleryEntry(
    'StandingRow',
    'with a tied game',
    (_) => const StandingRow(
      place: 4,
      row: Standing(
        id: 'heat-dome',
        name: 'Heat Dome',
        won: 1,
        lost: 1,
        tied: 1,
        points: 147.9,
      ),
      you: false,
    ),
  ),
  GalleryEntry(
    'GameRow',
    'in play and not started',
    (league) => Column(
      children: [
        GameRow(league.games[0][0], league.games[0][1], started: true),
        const GameRow(
          Side('Fog Machine', 0),
          Side('Squall Line', 0),
          started: false,
        ),
      ],
    ),
  ),
  GalleryEntry(
    'InfoCard',
    'a rule',
    (_) => const InfoCard(
      title: 'You have 8 cities',
      body: 'Each week 7 count and 1 sits out.',
    ),
  ),
  GalleryEntry(
    'FactRow',
    'a value and a sentence',
    (_) => const Column(
      children: [
        FactRow(label: 'Best city', text: 'Seattle ', number: '34.0'),
        FactRow(text: 'You are 3rd of 8', last: true),
      ],
    ),
  ),
  GalleryEntry(
    'PickRow',
    'plain and chosen',
    (league) => Column(
      children: [
        PickRow(city: league.cities['Juneau']!, selected: false, onTap: _none),
        PickRow(city: league.cities['Buffalo']!, selected: true, onTap: _none),
      ],
    ),
  ),
  GalleryEntry(
    'PickSlot',
    'picked cities and open picks',
    (_) => _row(const [
      PickChip('New Orleans'),
      PickChip('Chicago'),
      PickSlot(3, next: true),
      PickSlot(4, next: false),
    ]),
  ),
  GalleryEntry(
    'PickChip',
    'one city',
    (_) => _row(const [PickChip('Buffalo')]),
  ),
  GalleryEntry(
    'BottomBar',
    'one action',
    (_) => const BottomBar(
      inset: 0,
      child: PillButton('Pick Buffalo', id: _id, onTap: _none),
    ),
  ),
  GalleryEntry(
    'MetricSwitch',
    'snow chosen, with the legend',
    (_) => const Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        MetricSwitch(metric: Metric.snow, onChanged: _metric),
        BarLegend(Metric.snow),
      ],
    ),
  ),
  GalleryEntry(
    'MetricSwitch',
    'all chosen, under the legend on one line',
    (_) => const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BarLegend(null, across: true),
        Gap.h(Space.s10),
        MetricSwitch(metric: null, onChanged: _metric),
      ],
    ),
  ),
  GalleryEntry(
    'BarLegend',
    'every weather type',
    (_) => _row([for (final metric in Metric.shown) BarLegend(metric)]),
  ),
  GalleryEntry(
    'CityLabel',
    'mine, theirs, and no points',
    (_) => _row(const [
      CityLabel(name: 'Buffalo', value: '36.5'),
      CityLabel(name: 'Bangor', value: '42.0', mine: false),
      CityLabel(name: 'Miami'),
    ]),
  ),
  GalleryEntry(
    'BarCallout',
    'mine and theirs',
    (_) => _row(const [
      BarCallout('7.3 in', mine: true),
      BarCallout('27.4°F', mine: false),
    ]),
  ),
  GalleryEntry(
    'Readout',
    'a measurement',
    (_) => const Readout('fly: 478 frames, longest 9.7 ms', onTap: _none),
  ),
  GalleryEntry(
    'GameTabBar',
    'solid, My cities open',
    (_) => const GameTabBar(
      height: Space.tabBar + Space.bottomLeast,
      current: GameTab.cities,
      glass: false,
      onChanged: _tab,
    ),
  ),
  GalleryEntry(
    'GameTabBar',
    'glass, This week open',
    (_) => const GameTabBar(
      height: Space.tabBar + Space.bottomLeast,
      current: GameTab.week,
      glass: true,
      onChanged: _tab,
    ),
  ),
  GalleryEntry(
    'SubPage',
    'a title, Back and a link',
    (_) => _tall(
      Sizes.galleryFrame,
      const SubPage(
        title: 'Free cities (8)',
        onBack: _none,
        padding: EdgeInsets.zero,
        link: ('See all 72 cities', _none),
        children: [
          FreeRow(
            name: 'Cheyenne',
            line: 'Big snow Wed–Fri',
            guess: 48,
            onAdd: _none,
          ),
        ],
      ),
    ),
  ),
  GalleryEntry(
    'Glass',
    'over a bright ground',
    (_) => _tall(
      Sizes.galleryFrame,
      const Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Ink.soft, child: ScoreShade()),
          Padding(
            padding: EdgeInsets.all(Space.s24),
            child: Glass(
              tint: Ink.glassSheet,
              corners: Corners.sheetTop,
              child: Center(child: Text('Glass', style: Txt.body)),
            ),
          ),
        ],
      ),
    ),
  ),
  GalleryEntry(
    'SheetSurface',
    'with its shadow',
    (_) => _tall(
      Sizes.galleryFrame,
      const Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Ink.soft),
          CustomPaint(painter: SheetShadow()),
          Padding(
            padding: EdgeInsets.only(top: Effects.sheetShadowReach),
            child: SheetSurface(
              child: Column(
                children: [
                  Grabber(),
                  Text('A sheet', style: Txt.body),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  ),
  GalleryEntry(
    'Scrim',
    'light and deep',
    (_) => _tall(
      Sizes.strip,
      const Row(
        children: [
          Expanded(
            child: Scrim(id: _id, onTap: _none),
          ),
          Expanded(
            child: Scrim(id: _id, onTap: _none, deep: true),
          ),
        ],
      ),
    ),
  ),
  GalleryEntry(
    'GlobeVeil',
    'over a bright ground',
    (_) => _tall(
      Sizes.galleryFrame,
      const Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Ink.soft, child: ScoreShade()),
          GlobeVeil(shown: true, time: Motion.quick),
        ],
      ),
    ),
  ),
  GalleryEntry(
    'ScoreShade',
    'over a bright ground',
    (_) => _tall(
      Sizes.galleryFrame,
      const ColoredBox(color: Ink.soft, child: ScoreShade()),
    ),
  ),
  GalleryEntry(
    'Headline',
    'three lines, the last teal',
    (_) => const Headline(['Draft cities.', 'Play the', 'weather.']),
  ),
  GalleryEntry(
    'StepTicks',
    'three of five',
    (_) => _row(const [StepTicks(done: 3)]),
  ),
  GalleryEntry(
    'CastArt',
    'the mascot and a city’s toy',
    (_) => _row(const [
      CastArt(CastModel.mascot, size: Sizes.mascotSmall),
      CastArt(CastModel.cityBuffalo, size: Sizes.toy, label: 'Buffalo'),
    ]),
  ),
  GalleryEntry(
    'RuleCard',
    'snow',
    (_) => const RuleCard(
      metric: Metric.snow,
      amount: '0.2 in',
      worth: 'is 1 point',
    ),
  ),
  GalleryEntry(
    'InputField',
    'a name, and a name that is refused',
    (_) => Column(
      children: [
        InputField(
          id: _id,
          label: 'Name',
          controller: TextEditingController(text: 'Jordan Lee'),
        ),
        const Gap.h(Space.s16),
        InputField(
          id: _id,
          label: 'Team name',
          controller: TextEditingController(),
          error: 'Enter a name.',
        ),
      ],
    ),
  ),
  GalleryEntry(
    'SeatDots',
    'three of eight',
    (_) => const SeatDots(
      names: ['Lake Effect Mob', 'Squall Line', 'Heat Dome'],
      seats: 8,
      characters: {1: CastModel.bearAvatar, 2: CastModel.sunAvatar},
    ),
  ),
  GalleryEntry(
    'CountStepper',
    'a count in the middle, and one at its end',
    (_) => Column(
      children: [
        CountStepper(
          id: _id,
          value: 4,
          values: const [2, 4, 6, 8],
          unit: 'players',
          onChanged: (_) {},
        ),
        const Gap.h(Space.s12),
        CountStepper(
          id: _id,
          value: 8,
          values: const [2, 4, 6, 8],
          unit: 'players',
          onChanged: (_) {},
        ),
      ],
    ),
  ),
  GalleryEntry(
    'WeekSide',
    'my side ahead, and theirs',
    (_) => Column(
      children: [
        WeekSide(
          'Oklahoma City',
          left: true,
          bright: true,
          score: Text('36.5', style: Txt.numRowWin.tint(Ink.accentBright)),
        ),
        WeekSide(
          'Salt Lake City',
          left: false,
          bright: false,
          score: Text('0.5', style: Txt.numRow.tint(Ink.dim)),
        ),
      ],
    ),
  ),
  GalleryEntry(
    'PhotoTile',
    'a photo, and one that is on its way',
    (_) => SizedBox(
      height: Sizes.toy,
      child: _row([
        SizedBox.square(
          dimension: Sizes.toy,
          child: PhotoTile(
            id: _id,
            index: 0,
            picture: AssetImage(CastModel.mascot.art()),
            onTap: _none,
          ),
        ),
        const SizedBox.square(
          dimension: Sizes.toy,
          child: PhotoTile(id: _id, index: 1, picture: null, onTap: null),
        ),
      ]),
    ),
  ),
  GalleryEntry(
    'CropView',
    'a photo under the round window, zoomed in',
    (_) => SizedBox(
      height: Sizes.mascot,
      child: CropView(
        id: _id,
        picture: AssetImage(CastModel.mascot.art()),
        aspect: 1,
        crop: const PhotoCrop(zoom: 1.5),
        window: Sizes.mascotSmall,
        onChanged: (_) {},
      ),
    ),
  ),
  GalleryEntry(
    'Pinch',
    'a part that fingers move and zoom',
    (_) =>
        Pinch(id: _id, onChange: (_, _, _) {}, child: const CapsPill('Pinch')),
  ),
  GalleryEntry(
    'CodeBoxes',
    'a full code, and one that a person types',
    (_) => const Column(
      children: [
        CodeBoxes(code: 'K7M2QX', length: 6),
        Gap.h(Space.s16),
        CodeBoxes(code: 'K7M', length: 6, active: 3),
      ],
    ),
  ),
  GalleryEntry(
    'CodeEntry',
    'a code that no league has',
    (_) => CodeEntry(
      id: _id,
      controller: TextEditingController(text: 'K7M2QX'),
      length: 6,
      alphabet: '23456789ABCDEFGHJKMNPQRSTUVWXYZ',
      error: 'That invite code is not valid.',
      autofocus: false,
    ),
  ),
  GalleryEntry(
    'CodeCard',
    'a code to copy and to share',
    (_) => const CodeCard(code: 'K7M2QX', onCopy: _none, onShare: _none),
  ),
  GalleryEntry(
    'AvatarDot',
    'chosen, not chosen, large',
    (_) => _row(const [
      AvatarDot(CastModel.snowmanAvatar, selected: true, id: _id, onTap: _none),
      AvatarDot(CastModel.penguinAvatar, id: _id, onTap: _none),
      AvatarDot(CastModel.yetiAvatar, size: Sizes.mascotSmall),
    ]),
  ),
  GalleryEntry(
    'TextLink',
    'a second way',
    (_) => _row(const [TextLink('Look around first', id: _id, onTap: _none)]),
  ),
  GalleryEntry(
    'StepPage',
    'a step with its action and a second way',
    (_) => _tall(
      Sizes.stepFrame,
      const StepPage(
        padding: EdgeInsets.zero,
        onBack: _none,
        step: 2,
        action: PillButton('Continue', id: _id, onTap: _none),
        below: TextLink('Look around the sample league', id: _id, onTap: _none),
        children: [
          Headline(['Weather', 'makes points.']),
        ],
      ),
    ),
  ),
  GalleryEntry(
    'CityToy',
    'a toy, and a keycap for a city without one',
    (_) => _row(const [CityToy('Buffalo'), CityToy('Anchorage')]),
  ),
  GalleryEntry(
    'LiveMascot',
    'its picture, where no globe is',
    (_) => _row(const [LiveMascot(cast: null, size: Sizes.mascotSmall)]),
  ),
  GalleryEntry(
    'LiveAvatar',
    'the character in its circle: its picture, where no globe is',
    (_) => _row(const [
      LiveAvatar(CastModel.snowmanAvatar, id: _id, onTap: _none),
      LiveAvatar(CastModel.bearAvatar, id: _id, onTap: _none),
    ]),
  ),
  GalleryEntry(
    'LiveModel',
    'a gauge: its picture, where no globe is',
    (_) => _row(const [
      LiveModel(
        CastModel.snowGauge,
        slot: 'gallery',
        size: Sizes.gauge,
        child: CastArt(CastModel.snowGauge, size: Sizes.gauge),
      ),
    ]),
  ),
  GalleryEntry(
    'WeatherMascot',
    'its picture, where no globe is',
    (_) => _row([
      WeatherMascot(
        size: Sizes.mascotSmall,
        feet: 0,
        onWeather: null,
        weather: ValueNotifier(null),
      ),
    ]),
  ),
  GalleryEntry(
    'ScoreLine',
    'the word of the weather that plays takes its colour',
    (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScoreLine(weather: ValueNotifier(null)),
        ScoreLine(weather: ValueNotifier(IntroWeather.snow)),
        ScoreLine(weather: ValueNotifier(IntroWeather.heat)),
      ],
    ),
  ),
  GalleryEntry(
    'RuleLine',
    'a rate on one line, with a note and without',
    (_) => const Column(
      children: [
        RuleLine(
          metric: Metric.snow,
          model: CastModel.snowGauge,
          amount: '0.2 in',
          note: null,
          size: Sizes.gauge,
          play: 0,
          pop: kAlwaysDismissedAnimation,
          onTap: _none,
        ),
        RuleLine(
          metric: Metric.temperature,
          model: CastModel.heatGauge,
          amount: '0.5°F',
          note: 'above or below normal',
          size: Sizes.gauge,
          play: 0,
          pop: kAlwaysDismissedAnimation,
          onTap: _none,
        ),
      ],
    ),
  ),
  GalleryEntry(
    'CityTray',
    'eight toys, seven count',
    (_) => const CityTray([
      'Buffalo',
      'Seattle',
      'Phoenix',
      'Denver',
      'Miami',
      'Chicago',
      'Boston',
      'Reno',
    ]),
  ),
  GalleryEntry(
    'StepFlow',
    'a page of a flow: StepHeader, a FlowPart and the FlowAction',
    (_) => const SizedBox(
      height: Sizes.mascot,
      child: StepFlow(
        page: 0,
        order: 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StepHeader(onBack: _none, step: 2),
            FlowPart(child: Headline(['Weather', 'makes points.'])),
            Spacer(),
            FlowAction(
              child: PillButton('Continue', id: _id, onTap: _none),
            ),
          ],
        ),
      ),
    ),
  ),
  GalleryEntry(
    'WorkedExample',
    'a snow city’s week as a sum',
    (_) => const WorkedExample(
      city: 'Buffalo',
      slot: Slot.snow,
      steps: [('Snow this week', '7.3 in'), ('1 point for each', '0.2 in')],
      points: '36.5',
    ),
  ),
];
