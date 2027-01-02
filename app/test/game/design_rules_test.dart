// The design system's rules, as tests that read the source. They are
// absolute: there is no baseline, so one violation fails. Each rule says
// what to do in its place. See docs/screens/design-system.md.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// One Dart file: its code with comments and string contents taken out, and
/// the strings it holds.
class Source {
  Source(this.path) {
    final text = File(path).readAsStringSync();
    lines = text.split('\n').length;
    final out = StringBuffer();
    _lex(text, 0, out, false);
    code = out.toString();
  }

  final String path;
  late final String code;
  late final int lines;

  /// Each string literal and the line it starts on.
  final strings = <(int, String)>[];
  int _line = 1;

  bool get design => path.contains('lib/game/design/');
  bool get component => path.contains('lib/game/design/components/');

  /// Copies code to [out]. Leaves comments out and empties strings, so a
  /// rule never fires on a word in a comment or in a sentence.
  int _lex(String s, int i, StringBuffer out, bool untilBrace) {
    var depth = 0;
    while (i < s.length) {
      final c = s[i];
      if (c == '\n') _line++;
      if (s.startsWith('//', i)) {
        final end = s.indexOf('\n', i);
        i = end < 0 ? s.length : end;
        continue;
      }
      if (s.startsWith('/*', i)) {
        final end = s.indexOf('*/', i);
        _line += '\n'.allMatches(s.substring(i, end)).length;
        i = end + 2;
        continue;
      }
      if (c == "'" || c == '"') {
        final raw = i > 0 && s[i - 1] == 'r';
        final quote = s.startsWith(c * 3, i) ? c * 3 : c;
        final start = _line;
        final text = StringBuffer();
        i += quote.length;
        while (i < s.length && !s.startsWith(quote, i)) {
          if (s[i] == '\n') _line++;
          if (!raw && s[i] == r'\') {
            text.write(s[i + 1]);
            i += 2;
          } else if (!raw && s.startsWith(r'${', i)) {
            // Code inside a string is code.
            out.write(' ');
            i = _lex(s, i + 2, out, true);
            text.write('…');
          } else {
            text.write(s[i]);
            i++;
          }
        }
        i += quote.length;
        strings.add((start, text.toString()));
        out.write("''");
        continue;
      }
      if (untilBrace) {
        if (c == '{') depth++;
        if (c == '}') {
          if (depth == 0) return i + 1;
          depth--;
        }
      }
      out.write(c);
      i++;
    }
    return i;
  }

  int lineOf(int offset) =>
      '\n'.allMatches(code.substring(0, offset)).length + 1;
}

/// The arguments of the call whose opening parenthesis is at [open], split
/// at the top level.
List<String> arguments(String code, int open) {
  final parts = <String>[];
  var depth = 0, start = open + 1;
  for (var i = open; i < code.length; i++) {
    final c = code[i];
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c)) {
      depth--;
      if (depth == 0) {
        parts.add(code.substring(start, i).trim());
        break;
      }
    }
    if (c == ',' && depth == 1) {
      parts.add(code.substring(start, i).trim());
      start = i + 1;
    }
  }
  return parts.where((part) => part.isNotEmpty).toList();
}

final _number = RegExp(r'(?<![\w.])\d+(\.\d+)?\b');

/// A number written in place of a token. Zero is not a measurement, and
/// neither is half or twice of something, the rest of a fraction (`1 - t`)
/// or a field of a record (`pair.\$1`).
bool hasLiteral(String expression) => _number
    .allMatches(expression.replaceAll(RegExp(r'[/*] 2\b|\b1 - |\.\$\d+'), ''))
    .any((m) => double.parse(m[0]!) != 0);

/// How many lines in a row make a copy.
const copyWindow = 8;

/// The places where [copyWindow] lines in a row are the same, after the
/// lines that carry no meaning (brackets, overrides, imports) are left
/// out. One entry for each pair of places, at their first lines.
Set<String> copiedBlocks(List<(String, String)> files) {
  final seen = <String, (String, int)>{};
  final pairs = <String, String>{};
  for (final (path, code) in files) {
    final lines = [
      for (final (i, line) in code.split('\n').indexed)
        if (line.trim().length > 14 &&
            !line.trim().startsWith('import ') &&
            !line.trim().startsWith('export ') &&
            !line.trim().startsWith('@'))
          (i + 1, line.trim()),
    ];
    for (var i = 0; i + copyWindow <= lines.length; i++) {
      final block = [
        for (final (_, text) in lines.sublist(i, i + copyWindow)) text,
      ].join('\n');
      final at = (path, lines[i].$1);
      final first = seen.putIfAbsent(block, () => at);
      // The same lines in another file, or further down this one.
      if (first.$1 != at.$1 || (at.$2 - first.$2).abs() >= copyWindow) {
        pairs.putIfAbsent(
          '${first.$1} and ${at.$1}',
          () => '${first.$1}:${first.$2} and ${at.$1}:${at.$2}',
        );
      }
    }
  }
  return pairs.values.toSet();
}

/// How a control id reads (the same as Telemetry.shape).
final controlShape = RegExp(r'^[a-z0-9_]+(\.[a-z0-9_]+)+$');

/// Every widget that takes a control id: the doors, and the components
/// that pass an id on to a door.
const pressables = [
  'Tap',
  'Hold',
  'Drag',
  'ScrollWatch',
  'TouchWatch',
  'PillButton',
  'TextLink',
  'RoundButton',
  'ChipButton',
  'LinkRow',
  'AvatarDot',
  'LiveAvatar',
  'Scrim',
  'ActionBanner',
  'InputField',
  'CodeEntry',
  'CountStepper',
  'PhotoTile',
  'Pinch',
  'CropView',
  // WeekRow's own helper: it gives each of the row's targets its name.
  'target',
];

/// The ids whose last part the code fills in, and how the catalog writes
/// them.
const filledIds = {
  r"'filter.${item?.name ?? 'all'}'": 'filter.<metric>',
  r"'tab.${tab.name}'": 'tab.<tab>',
  r"'settings.${Telemetry.word(text)}'": 'settings.<row>',
};

/// The control ids of each file of lib/game, and each `id:` that is not a
/// text written at its control. An id is a literal, so the catalog can
/// name it: only a component may pass its own `id` on, and only the
/// gallery may use its one example id.
(List<(String, List<String>)> ids, List<String> faults) controlIds() {
  final out = <(String, List<String>)>[];
  final faults = <String>[];
  final call = RegExp('(?<![\\w.])(${pressables.join('|')})\\(');
  final literal = RegExp(r"^'([^'$]*)'$");
  final either = RegExp(r"^[\w.]+ \? '([^'$]*)' : '([^'$]*)'$");
  for (final entry in Directory('lib/game').listSync(recursive: true)) {
    if (!entry.path.endsWith('.dart')) continue;
    final text = File(entry.path).readAsStringSync();
    final component = entry.path.contains('lib/game/design/components/');
    final gallery = entry.path.endsWith('gallery.dart');
    final ids = <String>[];
    void fault(int at, String why) => faults.add(
      '${entry.path}:${'\n'.allMatches(text.substring(0, at)).length + 1}: '
      '$why',
    );
    for (final match in call.allMatches(text)) {
      final args = arguments(text, match.end - 1);
      // The class's own constructor is not a control, and neither is the
      // line that declares a helper.
      if (text.substring(0, match.start).endsWith('Widget ') ||
          args.isEmpty ||
          args.first.startsWith('{') ||
          args.any((arg) => arg.startsWith('this.'))) {
        continue;
      }
      final given = args.where((arg) => arg.startsWith('id:')).toList();
      if (given.isEmpty) {
        // A dot that cannot be tapped has no name.
        if (match[1] != 'AvatarDot' ||
            args.any((arg) => arg.startsWith('onTap:'))) {
          fault(match.start, '${match[1]} has no id');
        }
        continue;
      }
      final value = given.single.substring(3).trim();
      if (filledIds[value] case final id?) {
        ids.add(id);
      } else if (literal.firstMatch(value) case final found?) {
        ids.add(found[1]!);
      } else if (either.firstMatch(value) case final found?) {
        ids.addAll([found[1]!, found[2]!]);
      } else if (component &&
          const {'id', 'id!', 'widget.id'}.contains(value)) {
        // Passed on from the screen that named it.
      } else if (gallery && value == '_id') {
        ids.add('gallery.example');
      } else {
        fault(match.start, 'the id "$value" is not a text written here');
      }
    }
    // The door itself, called by name: the system's Back.
    for (final match in RegExp(
      r'Telemetry\.(tap|held|dragged)\(\s*([^,)]+)',
    ).allMatches(text)) {
      final value = match[2]!.trim();
      if (literal.firstMatch(value) case final found?) {
        ids.add(found[1]!);
      } else if (!(component && value == 'widget.id')) {
        fault(match.start, 'the id "$value" is not a text written here');
      }
    }
    if (ids.isNotEmpty) out.add((entry.path, ids));
  }
  return (out, faults);
}

void main() {
  final sources = [
    for (final entry in Directory('lib/game').listSync(recursive: true))
      if (entry.path.endsWith('.dart')) Source(entry.path),
    Source('lib/main.dart'),
  ]..sort((a, b) => a.path.compareTo(b.path));
  final screens = [
    for (final s in sources)
      if (!s.design) s,
  ];

  /// Fails with one line for each place a pattern occurs outside design/.
  void forbid(String what, RegExp pattern, String instead, {String? allow}) {
    final found = [
      for (final source in screens)
        if (allow == null || !source.path.endsWith(allow))
          for (final match in pattern.allMatches(source.code))
            '${source.path}:${source.lineOf(match.start)}: ${match[0]}',
    ];
    expect(found, isEmpty, reason: '$what outside lib/game/design. $instead');
  }

  group('a screen takes its look from the design system', () {
    test('no raw colour', () {
      forbid(
        'A raw colour',
        RegExp(r'\bColor(\.from\w+)?\(|\bColors\.|\bCupertinoColors\.'),
        'Use a role of Ink, or add one in design/colors.dart.',
      );
    });

    test('no text style built by hand', () {
      forbid(
        'A text style',
        RegExp(
          r'\bTextStyle\(|\bfontSize:|\bfontFamily:|\bFontVariation\b|\bletterSpacing:',
        ),
        'Use a style of Txt, with .tint(role) for another colour.',
      );
    });

    test('no shadow and no blur built by hand', () {
      forbid(
        'A shadow or a blur',
        RegExp(
          r'\bBoxShadow\(|\bImageFilter\.|\bMaskFilter\.|\bBackdropFilter\(',
        ),
        'Use Glass, SheetShadow or Effects.',
      );
    });

    test('no number in a padding, a gap, a radius or a duration', () {
      final found = <String>[];
      final calls = RegExp(
        r'\b(EdgeInsets(?:Directional)?\.\w+|SizedBox(?:\.square)?|Radius\.\w+|BorderRadius\.\w+|Duration|Offset)\(',
      );
      for (final source in screens) {
        // The scripted routes of the frame measurements time fingers.
        if (source.path.endsWith('perf.dart')) continue;
        for (final match in calls.allMatches(source.code)) {
          final name = match[1]!;
          var args = arguments(source.code, match.end - 1);
          if (name.startsWith('SizedBox')) {
            args = [
              for (final arg in args)
                if (RegExp(r'^(width|height|dimension):').hasMatch(arg)) arg,
            ];
          }
          if (args.any(hasLiteral)) {
            found.add(
              '${source.path}:${source.lineOf(match.start)}: '
              '$name(${args.join(', ')})',
            );
          }
        }
      }
      expect(
        found,
        isEmpty,
        reason:
            'Use Space, Sizes, Gap, Corners and Motion. A new size gets a '
            'name in design/space.dart.',
      );
    });

    test('no number as a size of a widget', () {
      final names = RegExp(
        r'\b(width|height|dimension|top|left|right|bottom|radius|strokeWidth|sigmaX|sigmaY|spacing|runSpacing|elevation|size): ',
      );
      final found = <String>[];
      for (final source in screens) {
        if (source.path.endsWith('perf.dart')) continue;
        for (final match in names.allMatches(source.code)) {
          // The expression runs to the next comma or bracket at its level.
          var depth = 0, end = match.end;
          for (; end < source.code.length; end++) {
            final c = source.code[end];
            if ('([{'.contains(c)) depth++;
            if (')]}'.contains(c) && --depth < 0) break;
            if (c == ',' && depth == 0) break;
          }
          final expression = source.code.substring(match.end, end);
          if (hasLiteral(expression)) {
            found.add(
              '${source.path}:${source.lineOf(match.start)}: '
              '${match[1]}: ${expression.trim()}',
            );
          }
        }
      }
      expect(
        found,
        isEmpty,
        reason:
            'Give the size a name in design/space.dart, or make a '
            'component.',
      );
    });

    test('no widget of another kit where a component exists', () {
      forbid(
        'A Material or Cupertino widget',
        RegExp(
          r'\b(ElevatedButton|FilledButton|TextButton|OutlinedButton|IconButton|FloatingActionButton|Card|Chip|ListTile|Divider|BottomNavigationBar|NavigationBar|TabBar|AppBar|Scaffold|SnackBar|AlertDialog|BottomSheet|Cupertino(?!App\b|ThemeData\b)\w+)\(',
        ),
        'Use the component in design/components.',
        allow: 'main.dart',
      );
      final kits = [
        for (final source in sources)
          if (!source.path.endsWith('main.dart'))
            for (final (line, text) in source.strings)
              if (text.contains('package:flutter/material.dart') ||
                  text.contains('cupertino'))
                '${source.path}:$line: $text',
      ];
      expect(kits, isEmpty, reason: 'The game imports flutter/widgets only.');
    });

    test('no print', () {
      final found = [
        for (final source in sources)
          for (final match in RegExp(
            r'(?<![\w.])(debugPrint|print)\(',
          ).allMatches(source.code))
            '${source.path}:${source.lineOf(match.start)}: ${match[0]}',
      ];
      expect(
        found,
        isEmpty,
        reason: 'The game has no logger yet: log nothing.',
      );
    });
  });

  group('a tap cannot be silent', () {
    // The three files that may hear a finger: Tap and Hold, Drag and
    // Finger, ScrollWatch and TouchWatch. Nothing else in lib/game or main.dart may use an API
    // that hears a touch, a key or a scroll, under any import prefix.
    bool door(Source source) =>
        source.path.endsWith('components/tap.dart') ||
        source.path.endsWith('components/drag.dart') ||
        source.path.endsWith('components/pinch.dart') ||
        source.path.endsWith('components/watch.dart');

    // What each other file may use, and why.
    const allowed = {
      // The app itself, the native globe view, and the recognizer that
      // gives the globe its touches.
      'lib/main.dart': {
        'CupertinoApp',
        'CupertinoThemeData',
        'UiKitView',
        'AndroidView',
        'EagerGestureRecognizer',
        'OneSequenceGestureRecognizer',
      },
      // The one text field: it records `client.field.edited` itself.
      'lib/game/design/components/input_field.dart': {'EditableText'},
      // The invite code's field, unseen under its boxes, inside a Tap.
      'lib/game/design/components/code_entry.dart': {'EditableText'},
      // The system's own menu, over a part that cannot act (Finger).
      'lib/game/design/components/system_menu.dart': {'UiKitView'},
    };

    test('a gesture has one door', () {
      final api = RegExp(
        r'\b(GestureDetector|RawGestureDetector|Listener|'
        r'NotificationListener|MouseRegion|TapRegion|TapRegionSurface|'
        r'Dismissible|Draggable|LongPressDraggable|DragTarget|'
        r'InteractiveViewer|InkWell|InkResponse|PageView|TabBarView|'
        r'KeyboardListener|RawKeyboardListener|CallbackShortcuts|'
        r'ReorderableListView|RefreshIndicator|\w*GestureRecognizer|'
        r'Cupertino\w+|TextButton|IconButton|ElevatedButton|OutlinedButton|'
        r'FilledButton|FloatingActionButton|Switch|Checkbox|Radio|Slider|'
        r'TextField|TextFormField|EditableText|UiKitView|AndroidView|'
        r'PlatformViewLink|HtmlElementView)\b',
      );
      // A handler that no component of ours has, on any widget.
      final handler = RegExp(
        r'\b(recognizer|onKey|onKeyEvent|onDismissed|onPageChanged|'
        r'onPointer\w+|onPan\w+|onScale\w+|onHover|onEnter|onExit|'
        r'on\w*Drag\w*|onLongPress\w*|onDoubleTap\w*|onSecondaryTap\w*|'
        r'onTapDown|onTapUp|onTapCancel|onTapOutside|onNotification)\s*:',
      );
      final found = <String>[];
      for (final source in sources) {
        if (door(source)) continue;
        final may = allowed[source.path] ?? const <String>{};
        for (final match in api.allMatches(source.code)) {
          if (may.contains(match[1])) continue;
          found.add(
            '${source.path}:${source.lineOf(match.start)}: ${match[1]}',
          );
        }
        for (final match in handler.allMatches(source.code)) {
          found.add(
            '${source.path}:${source.lineOf(match.start)}: ${match[1]}',
          );
        }
        // A Semantics that acts is a control with no door.
        for (final match in RegExp(r'\bSemantics\(').allMatches(source.code)) {
          for (final arg in arguments(source.code, match.end - 1)) {
            if (RegExp(r'^on[A-Z]\w*:').hasMatch(arg)) {
              found.add(
                '${source.path}:${source.lineOf(match.start)}: Semantics '
                'with ${arg.split(':').first}',
              );
            }
          }
        }
      }
      expect(
        found,
        isEmpty,
        reason:
            'Use Tap, Hold, Drag or ScrollWatch from design/components: '
            'they give the touch its haptic and its record. A drag is no '
            'exception, and neither is another import prefix.',
      );
    });

    test('the globe’s own controls are not in a player’s build', () {
      // lib/globe is lane globe's and outside these rules: its look
      // development controls have handlers with no record. So the one
      // way to them is closed in a release build.
      final main = File('lib/main.dart').readAsStringSync();
      expect(
        main,
        contains(
          'const _lookDev = !kReleaseMode || '
          "bool.fromEnvironment('LOOKDEV');",
        ),
      );
      expect(main, contains('lookDevelopment: _lookDev\n'));
      // The review tools (the gallery, the measured routes) are behind
      // the same constant, at each place that builds them.
      String read(String name) => File('lib/game/$name').readAsStringSync();
      expect(
        read('game_controller.dart'),
        contains(
          'const reviewTools = !kReleaseMode || '
          "bool.fromEnvironment('LOOKDEV');",
        ),
      );
      expect(read('shell.dart'), contains('tools: reviewTools ? _tools : '));
      expect(
        RegExp(r'reviewTools\s+\? GalleryPage\(').hasMatch(read('shell.dart')),
        isTrue,
      );
      expect(
        RegExp(r'\bGalleryPage\(').allMatches(read('shell.dart')),
        hasLength(1),
      );
      expect(
        read('league_page.dart'),
        contains('if (reviewTools && tools.isNotEmpty)'),
      );
      // The other place that builds them is the globe's capture and
      // benchmark modes, which only a launch argument starts.
      expect(RegExp(r'\bGlobeChrome\(').allMatches(main), hasLength(2));
      expect(main, contains('controller.mode.isNotEmpty'));
      for (final source in sources) {
        if (source.path.endsWith('lib/main.dart')) continue;
        expect(
          File(source.path).readAsStringSync(),
          isNot(contains("globe/chrome.dart'")),
          reason: source.path,
        );
      }
    });

    test('a control id is a text written at the control', () {
      final (ids, faults) = controlIds();
      final found = [...faults];
      for (final (path, list) in ids) {
        final seen = <String>{};
        for (final id in list) {
          if (!controlShape.hasMatch(id.replaceAll(RegExp('<[a-z]+>'), 'x'))) {
            found.add('$path: "$id" is not page.control in lower case');
          }
          if (!seen.add(id) && !path.endsWith('gallery.dart')) {
            found.add('$path: "$id" names two controls');
          }
        }
      }
      expect(
        found,
        isEmpty,
        reason:
            'Write the id as a text at the control ("page.control"), so '
            'that the catalog can name it.',
      );
    });

    test('the tracker has one door', () {
      final found = <String>[];
      for (final source in sources) {
        if (source.path.contains('lib/game/backend/')) continue;
        final calls = RegExp(r'\.track\(').allMatches(source.code).length;
        // The app's start gives the door its one sink.
        final allowed = source.path.endsWith('lib/main.dart') ? 1 : 0;
        if (calls > allowed) {
          found.add('${source.path}: $calls calls of .track(');
        }
        if (allowed == 0 &&
            File(source.path).readAsStringSync().contains('tracker.dart')) {
          found.add('${source.path} imports the tracker');
        }
      }
      expect(
        found,
        isEmpty,
        reason:
            'A screen records through Telemetry (design/telemetry.dart) or '
            'GameController.onEvent. Only the backend layer holds the '
            'tracker.',
      );
    });

    test('an event name is a text written where the event is made', () {
      final found = <String>[];
      for (final source in sources) {
        final text = File(source.path).readAsStringSync();
        int line(int at) => '\n'.allMatches(text.substring(0, at)).length + 1;
        // No name that is put together.
        for (final match in RegExp(r"'client\.[^'\n]*\$").allMatches(text)) {
          found.add('${source.path}:${line(match.start)}: a built name');
        }
        final tracker = source.path.endsWith('backend/tracker.dart');
        final telemetry = source.path.endsWith('design/telemetry.dart');
        for (final match in RegExp(
          r'(\.track|Telemetry\.event|_did|onEvent\?\.call)\(\s*([^\s,)]+)',
        ).allMatches(text)) {
          final value = match[2]!;
          if (value.startsWith("'client.")) continue;
          // The doors pass on the name that they were given.
          final passes =
              value == 'event' &&
              (tracker ||
                  source.path.endsWith('lib/main.dart') ||
                  source.path.endsWith('game_controller.dart'));
          final declares =
              value == 'String' || (tracker && value.startsWith('_'));
          if (passes || declares || (telemetry && value == 'name')) continue;
          found.add('${source.path}:${line(match.start)}: ${match[1]}($value');
        }
      }
      expect(
        found,
        isEmpty,
        reason:
            'Write the whole name, "client.feature.action", at the call: '
            'the catalog test reads names from the source.',
      );
    });

    test('every event name and control id is in the catalog', () {
      final page = File('../backend/docs/events.md').readAsStringSync();
      final client = page.substring(page.indexOf('## Client events'));
      final native = client.substring(
        client.indexOf('### From the native globe'),
        client.indexOf('### Controls'),
      );
      final controls = client.substring(client.indexOf('### Controls'));
      Set<String> named(String text, RegExp what) => {
        for (final line in text.split('\n'))
          if (line.startsWith('| `'))
            for (final match in what.allMatches(line.split('|')[1])) match[0]!,
      };
      final event = RegExp(r'client\.[a-z0-9_]+\.[a-z0-9_]+');
      final listed = named(
        client.substring(0, client.indexOf('### From the native globe')),
        event,
      );
      final made = {
        for (final source in sources)
          // An example is not a use.
          if (!source.path.endsWith('gallery.dart'))
            for (final (_, text) in source.strings)
              if (event.matchAsPrefix(text)?.end == text.length) text,
      };
      // The native globe's names: the list that lane globe makes from its
      // Swift, C++ and Kotlin emitters (docs/globe-events.json, checked by
      // its own test). The catalog's table names exactly these.
      final emitted = {
        for (final name in jsonDecode(
          File('docs/globe-events.json').readAsStringSync(),
        ) as List<dynamic>)
          name as String,
      };
      final fromGlobe = named(native, event);
      expect(emitted, isNotEmpty);
      expect(
        fromGlobe.difference(emitted),
        isEmpty,
        reason:
            'The catalog names a globe event that no native code makes. '
            'Take the row out, or add the native code.',
      );
      expect(
        emitted.difference(fromGlobe),
        isEmpty,
        reason:
            'The native code makes a globe event that the catalog does '
            'not name: add its row to "From the native globe".',
      );
      // The app's own two events about the globe are not native ones.
      expect(emitted.intersection(listed), isEmpty);
      expect(
        // The app may name a globe event to act on it: it does not make it.
        made.difference(listed).difference(fromGlobe),
        isEmpty,
        reason: 'Add the event to backend/docs/events.md, Client events.',
      );
      expect(
        listed.difference(made),
        isEmpty,
        reason: 'The catalog names a client event that no code makes.',
      );
      final ids = {for (final (_, found) in controlIds().$1) ...found};
      final table = named(
        controls,
        RegExp(r'[a-z0-9_]+(\.(<[a-z]+>|[a-z0-9_]+))+'),
      );
      expect(
        ids.difference(table),
        isEmpty,
        reason: 'Add the control to backend/docs/events.md, Controls.',
      );
      expect(
        table.difference(ids),
        isEmpty,
        reason: 'The catalog names a control that no code has.',
      );
    });

    test('the phone’s motor has one door', () {
      final found = [
        for (final source in sources)
          if (!source.path.endsWith('design/haptics.dart'))
            for (final match in RegExp(
              r'\bHapticFeedback\b',
            ).allMatches(source.code))
              '${source.path}:${source.lineOf(match.start)}',
      ];
      expect(found, isEmpty, reason: 'Use Haptics.play(Haptic.…).');
    });

    test('the wave package has one door, at a pinned version', () {
      final found = [
        for (final source in sources)
          if (!source.path.endsWith('design/components/wave_reveal.dart') &&
              source.code.contains('package:flutter_distortion_waves'))
            source.path,
      ];
      expect(found, isEmpty, reason: 'Use WaveReveal from the design system.');
      expect(
        File('pubspec.yaml').readAsStringSync(),
        contains(
          'url: https://github.com/michaelmcroskey/flutter_distortion_waves\n'
          '      ref: v0.1.0\n',
        ),
      );
    });

    test('a silent tap says who speaks for it', () {
      final found = <String>[];
      for (final source in sources) {
        if (source.path.endsWith('design/haptics.dart')) continue;
        final lines = File(source.path).readAsLinesSync();
        for (final (i, line) in lines.indexed) {
          if (!line.contains('Haptic.none')) continue;
          if (line.trim().startsWith('//')) continue;
          final above = i == 0 ? '' : lines[i - 1].trim();
          if (!above.startsWith('//')) found.add('${source.path}:${i + 1}');
        }
      }
      expect(
        found,
        isEmpty,
        reason:
            'Haptic.none needs a comment on the line above it that names '
            'the owner of the haptic: the globe, or the controller.',
      );
    });
  });

  test('the words a person reads follow the copy rules', () {
    final strikes = {
      RegExp(r'\b[Pp]lease\b'): 'no "please"',
      RegExp(r'\b[Ss]orry\b'): 'no apology',
      RegExp('[Ss]uccessfully'): 'say the outcome, or nothing',
      RegExp(r'\bFailed to\b|\bError\b'): 'write "Couldn’t <verb> the <thing>"',
      RegExp(r'\b(simply|just|easily)\b'): 'strike the word',
      RegExp(r'[A-Za-z…]!'): 'no exclamation mark',
      RegExp(r"[A-Za-z]'[A-Za-z]"): 'type ’, not \'',
      RegExp(r'\.\.\.'): 'type …, not three periods',
      RegExp(r'\b(Note|Important):'): 'say the fact, or nothing',
    };
    final found = <String>[];
    for (final source in sources) {
      for (final (line, text) in source.strings) {
        // A path or a key is not a sentence.
        if (text.contains('/') || text.contains('.dart')) continue;
        for (final entry in strikes.entries) {
          if (entry.key.hasMatch(text)) {
            found.add('${source.path}:$line: "$text": ${entry.value}');
          }
        }
      }
    }
    expect(found, isEmpty);
  });

  group('one component for each repeated element', () {
    final widget = RegExp(
      r'^class (\w+)(?:<[^>]+>)? extends (StatelessWidget|StatefulWidget)\b',
      multiLine: true,
    );
    final gallery = File('lib/game/gallery.dart').readAsStringSync();

    test('every component is in the gallery and in a screen', () {
      final dead = <String>[];
      for (final source in sources.where((s) => s.component)) {
        for (final match in widget.allMatches(source.code)) {
          final name = match[1]!;
          if (name.startsWith('_')) continue;
          final use = RegExp('\\b$name\\b');
          final users = [
            for (final other in sources)
              if (other.path != source.path &&
                  !other.path.endsWith('gallery.dart') &&
                  use.hasMatch(other.code))
                other.path,
          ];
          if (users.isEmpty) {
            dead.add('$name (${source.path}) is used by no screen');
          }
          if (!use.hasMatch(gallery)) {
            dead.add('$name (${source.path}) is not in the gallery');
          }
        }
      }
      expect(dead, isEmpty, reason: 'Delete the component, or use it.');
    });

    test('every component says what it is for', () {
      final silent = [
        for (final source in sources.where((s) => s.component))
          for (final match in RegExp(
            r'^(?!///)[^\n]*\nclass ([A-Z]\w*) extends (?:StatelessWidget|StatefulWidget|CustomPainter)',
            multiLine: true,
          ).allMatches(File(source.path).readAsStringSync()))
            '${match[1]} (${source.path})',
      ];
      expect(silent, isEmpty, reason: 'Start the class with a /// comment.');
    });

    test('every other design file is used', () {
      final dead = [
        for (final source in sources.where((s) => s.design && !s.component))
          if (!source.path.endsWith('design.dart'))
            for (final match in RegExp(
              r'^(?:abstract final )?(?:class|enum) (\w+)',
              multiLine: true,
            ).allMatches(source.code))
              if (!match[1]!.startsWith('_') &&
                  !sources.any(
                    (other) =>
                        other.path != source.path &&
                        RegExp('\\b${match[1]}\\b').hasMatch(other.code),
                  ))
                '${match[1]} (${source.path})',
      ];
      expect(dead, isEmpty);
    });

    test('a screen declares pages, not parts', () {
      final parts = RegExp(
        r'^class (_\w+) extends (StatelessWidget|StatefulWidget|CustomPainter|\w*Delegate)\b|'
        r'^class (\w+(?:Row|Card|Tag|Pill|Button|Banner|Header|Tile|Chip|Cell|Label|Bar|Title|Badge))\b',
        multiLine: true,
      );
      final found = [
        for (final source in screens)
          for (final match in parts.allMatches(source.code))
            '${source.path}:${source.lineOf(match.start)}: '
                '${match[1] ?? match[3]}',
      ];
      expect(
        found,
        isEmpty,
        reason:
            'A private widget in a screen, or a widget named like a part, '
            'is a component: move it to design/components and to the '
            'gallery.',
      );
    });

    test('no block of code is written twice', () {
      final copies = copiedBlocks([
        for (final source in sources) (source.path, source.code),
      ]);
      expect(
        copies,
        isEmpty,
        reason: 'Copied code. Make one component, or one function.',
      );
    });

    test('the copy rule finds a block that is written twice', () {
      final block = [
        for (var i = 0; i < copyWindow; i++) '  final value$i = compute($i);',
      ].join('\n');
      expect(copiedBlocks([('a.dart', block), ('b.dart', '$block\n')]), [
        'a.dart:1 and b.dart:1',
      ]);
      expect(copiedBlocks([('a.dart', block), ('b.dart', 'other')]), isEmpty);
    });
  });

  test('a file stays small enough to read', () {
    // A screen that grows past this is absorbing components. The largest
    // screen on December 29 was the shell, at 760 lines.
    const screenCeiling = 800, componentCeiling = 200;
    final big = [
      for (final source in sources)
        if (source.component && source.lines > componentCeiling ||
            !source.design &&
                RegExp(r'extends (StatelessWidget|State<)')
                    .hasMatch(source.code) &&
                source.lines > screenCeiling)
          '${source.path}: ${source.lines} lines',
    ];
    expect(big, isEmpty);
  });
}
