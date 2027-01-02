/// The one door for the record of what a person does on a screen. A tap,
/// a hold and a drag come here from their own doors (`Tap`, `Hold`,
/// `Drag`), so no control can be silent, and a screen never talks to the
/// tracker itself. The app gives the door its [sink] at the start. With
/// none (the bundled sample, a test) nothing is recorded.
abstract final class Telemetry {
  /// Gets each event: its name from the backend's docs/events.md, and its
  /// flat properties.
  static void Function(String event, Map<String, Object> properties)? sink;

  /// How a control id reads: `page.control`, lower case.
  static final shape = RegExp(r'^[a-z0-9_]+(\.[a-z0-9_]+)+$');

  /// A label as one word of a control id: "Sign out" is `sign_out`.
  static String word(String label) => label
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  /// A finger tapped the control [id].
  static void tap(String id, [Map<String, Object>? more]) =>
      event('client.ui.tapped', {'control': id, ...?more});

  /// A finger stayed on the control [id] for [ms], then lifted.
  static void held(String id, int ms, [Map<String, Object>? more]) =>
      event('client.ui.held', {'control': id, 'ms': ms, ...?more});

  /// A finger dragged the control [id] and lifted. [outcome] says what the
  /// drag did.
  static void dragged(
    String id, {
    required double dx,
    required double dy,
    required int ms,
    String? outcome,
  }) => event('client.ui.dragged', {
    'control': id,
    'dx': dx.round(),
    'dy': dy.round(),
    'ms': ms,
    'outcome': ?outcome,
  });

  /// Fingers moved and zoomed the control [id] and lifted: how far it
  /// went, and how much larger it is.
  static void pinched(
    String id, {
    required double dx,
    required double dy,
    required double scale,
    required int ms,
  }) => event('client.ui.pinched', {
    'control': id,
    'dx': dx.round(),
    'dy': dy.round(),
    'scale': (scale * 100).round() / 100,
    'ms': ms,
  });

  /// Something that is not a tap, a hold or a drag.
  static void event(String name, [Map<String, Object> properties = const {}]) {
    assert(name.startsWith('client.'), name);
    sink?.call(name, properties);
  }
}
