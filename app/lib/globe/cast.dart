/// Names in the signed native model catalog. Asset paths never cross the
/// platform channel.
enum CastModel {
  mascot,
  snowGauge,
  rainGauge,
  heatGauge,
  coldGauge,
  lightning,
  stamp,
  crown,
  snowPuff,
  snowDump,
  rainBurst,
  heatShimmer,
  coldSnap,
  titleGauge,
  weekTrophy,
  seasonTrophy,
  snowBadge,
  upsetBadge,
  lineupBadge,
  inviteTicket,
  bearAvatar,
  boltAvatar,
  cactusAvatar,
  dropAvatar,
  penguinAvatar,
  snowmanAvatar,
  sunAvatar,
  yetiAvatar,
  // City models
  cityBuffalo('buffalo'),
  citySeattle('seattle'),
  cityPhoenix('phoenix'),
  citySanAntonio('san-antonio'),
  cityMiami('miami'),
  cityDenver('denver'),
  cityChicago('chicago'),
  cityNewOrleans('new-orleans'),
  cityPortland('portland'),
  cityOrlando('orlando'),
  cityCleveland('cleveland'),
  cityReno('reno'),
  cityKansasCity('kansas-city'),
  citySiouxFalls('sioux-falls'),
  cityBangor('bangor'),
  cityLosAngeles('los-angeles'),
  cityBoston('boston'),
  cityMinneapolis('minneapolis'),
  citySaltLakeCity('salt-lake-city'),
  cityAtlanta('atlanta'),
  cityFargo('fargo'),
  cityLasVegas('las-vegas'),
  cityPittsburgh('pittsburgh'),
  citySanFrancisco('san-francisco'),
  cityDetroit('detroit'),
  cityNashville('nashville'),
  cityBoise('boise'),
  cityAlbuquerque('albuquerque'),
  cityNewYork('new-york'),
  cityRaleigh('raleigh'),
  cityHouston('houston'),
  cityBillings('billings'),
  cityOmaha('omaha'),
  citySpokane('spokane'),
  cityTampa('tampa'),
  cityElPaso('el-paso'),
  cityMilwaukee('milwaukee'),
  cityPhiladelphia('philadelphia'),
  cityDallas('dallas'),
  citySanDiego('san-diego'),
  cityBurlington('burlington'),
  cityCheyenne('cheyenne'),
  cityCharleston('charleston'),
  cityStLouis('st-louis'),
  citySyracuse('syracuse'),
  cityRochester('rochester'),
  cityErie('erie'),
  cityDuluth('duluth'),
  cityIndianapolis('indianapolis'),
  cityColumbus('columbus'),
  cityWashington('washington'),
  cityCaribou('caribou'),
  cityCharlotte('charlotte'),
  cityMemphis('memphis'),
  cityJacksonville('jacksonville'),
  cityMobile('mobile'),
  cityAustin('austin'),
  cityOklahomaCity('oklahoma-city'),
  cityTucson('tucson'),
  citySacramento('sacramento'),
  cityAnchorage('anchorage'),
  cityFairbanks('fairbanks'),
  cityJuneau('juneau'),
  cityHonolulu('honolulu'),
  citySavannah('savannah'),
  cityRichmond('richmond'),
  cityBirmingham('birmingham'),
  cityTulsa('tulsa'),
  cityMadison('madison'),
  cityDesMoines('des-moines'),
  cityLouisville('louisville'),
  cityCincinnati('cincinnati');

  // End city models

  const CastModel([this.cityId]);

  /// Public scorer ID, such as 'new-orleans'. Missing for non-city models.
  final String? cityId;

  static final _byCity = {for (final model in values) ?model.cityId: model};

  static CastModel? forCity(String id) => _byCity[id];

  /// A bundled 3× plate for a row or a full-size thermal fallback.
  String art({double points = 96}) {
    final suffix = cityId == null || points > 44
        ? ''
        : points > 28
        ? '-44'
        : '-28';
    return 'assets/cast/$name$suffix.webp';
  }
}

enum CastClip {
  wave,
  point,
  rain,
  snow,
  heat,
  cheer,
  gauge,
  wait,
  oops,
  dance,
  shuffle,
  welcome,
  landing,
}

/// The left avatar owns the slot. Flex is a left win, slump a right win.
enum RivalryBeat {
  stare('Stare'),
  flex('Flex'),
  slump('Slump'),
  shake('Shake');

  const RivalryBeat(this._key);
  final String _key;

  static const _names = {
    CastModel.bearAvatar: 'Bear',
    CastModel.boltAvatar: 'Bolt',
    CastModel.cactusAvatar: 'Cactus',
    CastModel.dropAvatar: 'Drop',
    CastModel.penguinAvatar: 'Penguin',
    CastModel.snowmanAvatar: 'Snowman',
    CastModel.sunAvatar: 'Sun',
    CastModel.yetiAvatar: 'Yeti',
  };

  String _track(String role, CastModel model) {
    final name = _names[model];
    if (name == null) {
      throw ArgumentError.value(model, 'model', 'Expected a rivalry avatar');
    }
    return '$role$_key$name';
  }
}

/// Actions run on the iOS display clock and return to a breathing hold.
/// Nudge uses a bust. The other actions use the mascot.
enum CastInteraction {
  welcome,
  lean,
  measure,
  hug,
  snow,
  bump,
  spin,
  peek,
  slip,
  nudge,
}

/// The anchor is the centre of the actor's feet. A screen fraction stays
/// stable when the drawable changes resolution. Heights use logical points.
final class CastAnchor {
  const CastAnchor.globe({this.x = .493, this.y = .295, this.height = 164})
    : _plane = 'globe';

  const CastAnchor.card({
    required this.x,
    required this.y,
    required this.height,
  }) : _plane = 'card';

  const CastAnchor.location({
    required double latitude,
    required double longitude,
    this.height = 84,
  }) : _plane = 'location',
       x = latitude,
       y = longitude;

  final String _plane;
  final double x, y, height;

  Map<String, Object> _payload() {
    final valid = _plane == 'location'
        ? x.abs() <= 90 && y.abs() <= 180
        : x >= 0 && x <= 1 && y >= 0 && y <= 1;
    if (!valid || !height.isFinite || height < 8 || height > 1600) {
      throw ArgumentError('Invalid cast anchor');
    }
    return {'plane': _plane, 'x': x, 'y': y, 'height': height};
  }
}

final _castName = RegExp(r'^[A-Za-z0-9_]{1,64}$');

/// The first submitted frame that crosses a contact in an authored cue.
/// [hit] is the contact offset in seconds, [seconds] the total duration.
/// Under Reduce Motion a single callback accompanies the still pose.
final class CastHit {
  const CastHit._(
    this.slot,
    this.cue,
    this.index,
    this.tick,
    this.hit,
    this.seconds,
    this.reduced,
  );

  final String slot, cue;
  final int index, tick;
  final double hit, seconds;
  final bool reduced;

  static CastHit? tryParse(Object? data) {
    if (data is! Map) return null;
    final slot = data['slot'], cue = data['cue'];
    final index = data['index'], tick = data['tick'];
    final hit = data['hit'], seconds = data['seconds'];
    final reduced = data['reduced'];
    if (slot is! String ||
        slot.isEmpty ||
        slot.length > 48 ||
        cue is! String ||
        !_castName.hasMatch(cue) ||
        index is! int ||
        index < 0 ||
        tick is! int ||
        tick < index ||
        tick > 12000 ||
        hit is! num ||
        !hit.isFinite ||
        (hit - tick / 600).abs() > 0.000001 ||
        seconds is! num ||
        !seconds.isFinite ||
        seconds <= 0 ||
        seconds > 20 ||
        seconds < hit ||
        reduced is! bool) {
      return null;
    }
    return CastHit._(
      slot,
      cue,
      index,
      tick,
      hit.toDouble(),
      seconds.toDouble(),
      reduced,
    );
  }
}

/// The native display link owns the pose and playback clock.
final class GlobeCast {
  GlobeCast(this._send, {this._onMood, this._onFirstFrame});

  /// Optional synchronous feedback, independent of widget rebuilds.
  void Function(CastHit hit)? onHit;

  final Future<void> Function(Map<String, Object>) _send;
  final Future<void> Function(String?)? _onMood;
  final Future<bool> Function()? _onFirstFrame;

  /// Wait before the welcome entrance. Recheck the active page afterwards.
  /// Standalone test actors have no platform image to wait for.
  Future<bool> get firstFrame => _onFirstFrame?.call() ?? Future.value(true);

  /// Welcome only. Pair a weather cue with snow, rain, heat or cold.
  /// Clear with null on exit. The renderer owns the transition clock.
  Future<void> mood(String? value) async => _onMood?.call(value);

  Map<String, String> _cue(String? cue, String? prop, String? propCue) {
    if (cue == null && prop == null && propCue == null) return const {};
    if (cue == null ||
        !_castName.hasMatch(cue) ||
        (prop == null) != (propCue == null) ||
        prop != null && !_castName.hasMatch(prop) ||
        propCue != null && !_castName.hasMatch(propCue)) {
      throw ArgumentError(
        'Expected a cue name and an optional prop and propCue pair',
      );
    }
    return {'cue': cue, 'prop': ?prop, 'propCue': ?propCue};
  }

  Future<void> prepare(CastModel model) =>
      _send({'action': 'prepare', 'model': model.name});

  /// By default the model and its props stay in front of city annotations.
  /// [cue] names a bundled take. Required props follow the catalog. Pass
  /// [prop] and [propCue] together to include an optional companion or
  /// select the right avatar for a rivalry. See [placeRivalry].
  /// Set [allowCityOverlap] for an actor in the scene that a closer bar
  /// may occlude and that markers and labels may cover.
  Future<void> place({
    String slot = 'hero',
    CastModel model = CastModel.mascot,
    CastClip clip = CastClip.wave,
    String? cue,
    String? prop,
    String? propCue,
    CastAnchor anchor = const CastAnchor.globe(),
    double fill = 0,
    bool allowCityOverlap = false,
  }) => _send({
    'action': 'place',
    'slot': slot,
    'model': model.name,
    'clip': clip.name,
    ..._cue(cue, prop, propCue),
    'fill': _level(fill),
    if (allowCityOverlap) 'allowCityOverlap': true,
    ...anchor._payload(),
  });

  /// [clip] is the mascot fallback. A [cue] may animate any compatible model.
  /// Repeating play restarts a take. A layout-only place keeps its clock.
  Future<void> play(
    CastClip clip, {
    String slot = 'hero',
    String? cue,
    String? prop,
    String? propCue,
  }) => _send({
    'action': 'play',
    'slot': slot,
    'clip': clip.name,
    ..._cue(cue, prop, propCue),
  });

  /// Place an ordered pair on one anchor. Both teams may use the same avatar.
  Future<void> placeRivalry({
    required CastModel left,
    required CastModel right,
    required RivalryBeat beat,
    required CastAnchor anchor,
    String slot = 'hero',
    bool allowCityOverlap = false,
  }) => place(
    slot: slot,
    model: left,
    anchor: anchor,
    allowCityOverlap: allowCityOverlap,
    cue: beat._track('duel', left),
    prop: right.name,
    propCue: beat._track('rival', right),
  );

  /// Start a beat on an existing pair. To replace [left], use [placeRivalry].
  Future<void> playRivalry({
    required CastModel left,
    required CastModel right,
    required RivalryBeat beat,
    String slot = 'hero',
  }) => play(
    CastClip.wave,
    slot: slot,
    cue: beat._track('duel', left),
    prop: right.name,
    propCue: beat._track('rival', right),
  );

  /// Play against an existing cast slot. Keep the current fill when
  /// omitted, except for the full-gauge celebration.
  Future<void> interact({
    String slot = 'hero',
    CastModel prop = CastModel.snowGauge,
    required CastInteraction action,
    double? fill,
  }) {
    if (prop != CastModel.snowGauge) {
      throw ArgumentError.value(prop, 'prop', 'Expected the snow gauge');
    }
    return _send({
      'action': 'interact',
      'slot': slot,
      'prop': prop.name,
      'move': action.name,
      if (fill != null) 'fill': _level(fill),
    });
  }

  /// Normalized reading. The native display clock interpolates for 1.2 s.
  Future<void> setFill(double fraction, {String slot = 'hero'}) =>
      _send({'action': 'fill', 'slot': slot, 'value': _level(fraction)});

  Future<void> score({String slot = 'hero'}) =>
      _send({'action': 'score', 'slot': slot});

  /// A missing slot clears the entire cast and releases resident meshes.
  Future<void> clear({String? slot}) =>
      _send({'action': 'clear', 'slot': ?slot});

  double _level(double value) {
    if (!value.isFinite || value < 0 || value > 1) {
      throw RangeError.range(value, 0, 1, 'fraction');
    }
    return value;
  }
}
