import 'dart:convert';
import 'dart:io';

/// The private Swift emitter takes a literal suffix. Read actual calls, not
/// arbitrary quoted strings (for example a field, a comment or a test).
List<String> globeEvents(String swift) {
  final tokens = RegExp(
    r'//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|\bfunc\s+telemetry\b|'
    r'\btelemetry\s*\(\s*(?:"([a-z][a-z0-9_]{0,48})"\s*,)?',
  );
  final names = <String>{};
  for (final token in tokens.allMatches(swift)) {
    if (!token[0]!.startsWith('telemetry')) continue;
    if (token[1] == null) {
      throw FormatException(
        'Expected a literal telemetry name',
        swift,
        token.start,
      );
    }
    names.add('client.globe.${token[1]}');
  }
  if (names.isEmpty) throw StateError('No native globe events found');
  return names.toList()..sort();
}

const manifest = 'docs/globe-events.json';

List<String> nativeEvents() =>
    globeEvents(File('ios/Runner/GlobeScene.swift').readAsStringSync());

/// Run from app/ after changing the native events. The file is used only
/// by tools and tests. Neither app needs to load a catalog to send a tap.
void main() {
  const pretty = JsonEncoder.withIndent('  ');
  File(manifest).writeAsStringSync('${pretty.convert(nativeEvents())}\n');
}
