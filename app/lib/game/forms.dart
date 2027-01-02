import 'design/design.dart';

// A form refused what the person typed, before any call: one record with
// the field and the reason, never the text.
void formRefused(String field, String text, String? error) {
  if (error == null) return;
  Telemetry.event('client.form.refused', {
    'field': field,
    'reason': text.trim().isEmpty ? 'empty' : 'too_long',
    'length': text.trim().length,
  });
}
