import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../../model.dart';
import '../design.dart';

/// The weather that the mascot plays on the welcome, one after the other.
enum IntroWeather {
  snow(Cues.weatherSnow, Metric.snow),
  rain(Cues.weatherRain, Metric.rain),
  heat(Cues.weatherHeat, Metric.temperature),
  cold(Cues.weatherCold, Metric.temperature);

  const IntroWeather(this.cue, this.metric);

  /// The mascot's take, and the weather type that scores for it.
  final String cue;
  final Metric metric;
}

/// The mascot on the globe's upper edge. With the globe's cast it is the
/// 3D model: it comes in, then plays one weather after the other, and the
/// globe's map shows that weather. Its picture holds the place until the
/// model stands there, and where there is no globe. The model leaves when
/// the page starts to leave: the globe moves then, and the model would
/// stand in the air.
class WeatherMascot extends StatefulWidget {
  const WeatherMascot({
    super.key,
    required this.size,
    required this.feet,
    required this.onWeather,
    required this.weather,
  });

  final double size;

  /// The feet, as a share of the screen's height.
  final double feet;

  /// Shows a weather on the globe's map. Null: the map as it was.
  final void Function(IntroWeather? weather)? onWeather;
  final ValueNotifier<IntroWeather?> weather;

  @override
  State<WeatherMascot> createState() => _WeatherMascotState();
}

class _WeatherMascotState extends State<WeatherMascot> {
  static const _slot = 'hero';

  GlobeCast? _cast;
  FlowScope? _flow;
  bool _live = false, _placed = false, _reduced = false;
  Timer? _next;
  int _turn = 0;

  bool get _settled {
    final flow = _flow;
    return flow == null || flow.live && flow.presence.value > 0.995;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cast = CastScope.of(context);
    _reduced = MediaQuery.disableAnimationsOf(context);
    final flow = FlowScope.of(context);
    if (!identical(flow?.presence, _flow?.presence)) {
      _flow?.presence.removeListener(_sync);
      flow?.presence.addListener(_sync);
    }
    _flow = flow;
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (!mounted) return;
    final cast = _cast;
    if (cast == null || !_settled) return _leave();
    if (_placed) return;
    _placed = true;
    unawaited(_enter(cast));
  }

  Future<void> _enter(GlobeCast cast) async {
    try {
      // Before the call: the contact can come before its answer.
      Takes.enter(_slot, Cues.enter);
      await cast.place(
        clip: CastClip.welcome,
        cue: Cues.enter,
        anchor: CastAnchor.globe(x: 0.5, y: widget.feet, height: widget.size),
      );
      Telemetry.event('client.moment.started', {
        'moment': Cues.enter,
        'cue': Cues.enter,
        'staged': false,
      });
      if (!mounted || !_placed) return;
      setState(() => _live = true);
      // With Reduce Motion the mascot holds its still, in no weather.
      if (Motion.loops && !_reduced) _next = Timer(Motion.castEnter, _play);
    } on Exception {
      // No model: the picture stays.
      _placed = false;
    }
  }

  void _play() {
    final cast = _cast;
    if (!mounted || cast == null) return;
    final weather = IntroWeather.values[_turn++ % IntroWeather.values.length];
    Takes.leave(_slot, Cues.enter);
    widget.weather.value = weather;
    widget.onWeather?.call(weather);
    unawaited(
      cast.play(CastClip.wave, cue: weather.cue).catchError((Object _) {}),
    );
    _next = Timer(Motion.castPlay, () {
      if (!mounted) return;
      unawaited(
        cast.play(CastClip.wave, cue: Cues.breath).catchError((Object _) {}),
      );
      _next = Timer(Motion.castRest, _play);
    });
  }

  void _leave() {
    if (!_placed) return;
    _placed = false;
    _stop();
    if (_live) setState(() => _live = false);
  }

  void _stop() {
    _next?.cancel();
    Takes.leave(_slot, Cues.enter);
    if (widget.weather.value != null) {
      // After this frame: a listener may be in its build now.
      final weather = widget.weather;
      scheduleMicrotask(() => weather.value = null);
    }
    widget.onWeather?.call(null);
    // The same call is safe when no model was placed.
    unawaited(_cast?.clear(slot: _slot).catchError((Object _) {}));
  }

  @override
  void dispose() {
    _flow?.presence.removeListener(_sync);
    _next?.cancel();
    Takes.leave(_slot, Cues.enter);
    widget.onWeather?.call(null);
    unawaited(_cast?.clear(slot: _slot).catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FlowPart(
    child: AnimatedOpacity(
      opacity: _live ? 0 : 1,
      duration: _live ? Motion.quick : Duration.zero,
      curve: const Interval(0.5, 1),
      child: CastArt(CastModel.mascot, size: widget.size),
    ),
  );
}
