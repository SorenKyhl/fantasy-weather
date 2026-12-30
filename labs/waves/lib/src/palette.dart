part of 'style.dart';

/// An ordered loop of up to nine opaque colours plus the two fringes.
/// Keep [colors] immutable. [light] is optional for a custom palette.
@immutable
class WavePalette {
  const WavePalette({
    required this.colors,
    required this.ahead,
    required this.behind,
    this.light,
  });

  final List<Color> colors;
  final Color ahead, behind;
  final WavePalette? light;

  /// A single hue with lifted and shaded variations.
  factory WavePalette.single(Color color) {
    Color tint(double amount) =>
        Color.lerp(color, const Color(0xffffffff), amount)!;
    Color shade(double amount) =>
        Color.lerp(color, const Color(0xff000000), amount)!;
    return WavePalette(
      colors: [color, tint(.25), color, shade(.15)],
      ahead: tint(.45),
      behind: shade(.3),
      light: WavePalette(
        colors: [color, tint(.1), color, shade(.15)],
        ahead: color,
        behind: shade(.3),
      ),
    );
  }

  // Public Distortion Waves palette values. See NOTICES.
  static const colorful = WavePalette(
    colors: [
      Color(0xffffc915),
      Color(0xff7ec4ff),
      Color(0xffb428e6),
      Color(0xffeb64a0),
      Color(0xffffb07a),
      Color(0xff9aa0ff),
      Color(0xff7fd9ee),
    ],
    ahead: Color(0xffff7ab6),
    behind: Color(0xff5abeff),
    light: WavePalette(
      colors: [
        Color(0xffffba00),
        Color(0xff46a0ff),
        Color(0xffb428e6),
        Color(0xffeb5a96),
        Color(0xffff8c50),
        Color(0xff786eff),
        Color(0xff28bedc),
      ],
      ahead: Color(0xffeb5a96),
      behind: Color(0xff46a0ff),
    ),
  );
  static const green = WavePalette(
    colors: [
      Color(0xff35ba00),
      Color(0xff8ceb5a),
      Color(0xff00c46e),
      Color(0xffbefa82),
      Color(0xff28a03c),
      Color(0xff6ee1a0),
      Color(0xff5ad228),
    ],
    ahead: Color(0xffc4ff78),
    behind: Color(0xff009646),
    light: WavePalette(
      colors: [
        Color(0xff35ba00),
        Color(0xff28a03c),
        Color(0xff00c46e),
        Color(0xff5ad228),
        Color(0xff009646),
        Color(0xff3cc878),
        Color(0xff46b414),
      ],
      ahead: Color(0xff35ba00),
      behind: Color(0xff009646),
    ),
  );
  static const ocean = WavePalette(
    colors: [
      Color(0xff2878ff),
      Color(0xff5ac8ff),
      Color(0xff1450c8),
      Color(0xff78e6f0),
      Color(0xff3c96ff),
      Color(0xff96b4ff),
      Color(0xff00b4dc),
    ],
    ahead: Color(0xff96e6ff),
    behind: Color(0xff1e46dc),
    light: WavePalette(
      colors: [
        Color(0xff2878ff),
        Color(0xff1450c8),
        Color(0xff3c96ff),
        Color(0xff008cdc),
        Color(0xff1e46dc),
        Color(0xff5a82ff),
        Color(0xff00a0e6),
      ],
      ahead: Color(0xff3c96ff),
      behind: Color(0xff1e46dc),
    ),
  );
  static const sunset = WavePalette(
    colors: [
      Color(0xffff8c3c),
      Color(0xffff5a78),
      Color(0xffffc850),
      Color(0xfff0465a),
      Color(0xffffaa78),
      Color(0xffdc5ac8),
      Color(0xffff7850),
    ],
    ahead: Color(0xffffdc78),
    behind: Color(0xffc83ca0),
    light: WavePalette(
      colors: [
        Color(0xffff8c3c),
        Color(0xffff5a78),
        Color(0xfff09628),
        Color(0xfff0465a),
        Color(0xffff7850),
        Color(0xffdc5ac8),
        Color(0xffeb643c),
      ],
      ahead: Color(0xffff8c3c),
      behind: Color(0xffc83ca0),
    ),
  );
  static const mono = WavePalette(
    colors: [
      Color(0xfff0f0f5),
      Color(0xffc8cdd7),
      Color(0xffffffff),
      Color(0xffaaafbe),
      Color(0xffe1e4eb),
      Color(0xffbec3cd),
      Color(0xfff5f5fa),
    ],
    ahead: Color(0xffffffff),
    behind: Color(0xffa0a5b4),
    light: WavePalette(
      colors: [
        Color(0xff969aa2),
        Color(0xff787c86),
        Color(0xffafb2ba),
        Color(0xff696d76),
        Color(0xff8c9098),
        Color(0xffa5a8b0),
        Color(0xff80848c),
      ],
      ahead: Color(0xffafb2ba),
      behind: Color(0xff646870),
    ),
  );
}
