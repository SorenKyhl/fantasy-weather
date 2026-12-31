import 'dart:convert';
import 'dart:io';

/// Swift and Kotlin use telemetry("suffix", ...), native C++ uses
/// track("suffix", ...) or a complete event in a JSON envelope.
/// Skip comments, declarations and unrelated strings such as field names.
List<String> globeEvents(String source, {bool android = false}) {
  final tokens = RegExp(
    r'//[^\n]*|/\*[\s\S]*?\*/|\b(?:func|fun)\s+telemetry\b|'
    r'"event"\s*,\s*"client\.globe\.([a-z][a-z0-9_]{0,48})"|'
    r'"(?:\\.|[^"\\])*"|\btrack\s*\(\s*"([a-z][a-z0-9_]{0,48})"\s*,|'
    r'\btelemetry\s*\(\s*(?:"([a-z][a-z0-9_]{0,48})"\s*,)?',
  );
  final names = <String>{};
  for (final token in tokens.allMatches(source)) {
    final suffix = android ? token[1] ?? token[2] ?? token[3] : token[3];
    if (suffix != null) {
      names.add('client.globe.$suffix');
    } else if (token[0]!.startsWith('telemetry')) {
      throw FormatException(
        'Expected a literal telemetry name',
        source,
        token.start,
      );
    }
  }
  if (names.isEmpty) throw StateError('No native globe events found');
  return names.toList()..sort();
}

const manifest = 'docs/globe-events.json';

List<String> nativeEvents() =>
    globeEvents(File('ios/Runner/GlobeScene.swift').readAsStringSync());

List<String> androidEvents() {
  final files = Directory('android/app/src/main').listSync(recursive: true);
  return globeEvents(
    files
        .whereType<File>()
        .where((file) => RegExp(r'\.(kt|cpp|hpp)$').hasMatch(file.path))
        .map((file) => file.readAsStringSync())
        .join('\n'),
    android: true,
  );
}

/// Run from app/ after changing the native events. The file is used only
/// by tools and tests. Neither app needs to load a catalog to send a tap.
void main() {
  const pretty = JsonEncoder.withIndent('  ');
  File(manifest).writeAsStringSync('${pretty.convert(nativeEvents())}\n');
}
