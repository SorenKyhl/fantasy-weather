import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design.dart';

/// One line of text that a person types, under its label. With an [error]
/// its border is red and the line below says what to change.
class InputField extends StatefulWidget {
  const InputField({
    super.key,
    required this.id,
    required this.label,
    required this.controller,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.capitals = TextCapitalization.words,
    this.autofocus = false,
  });

  final String label;

  /// The field's name in the record: `page.field`. The record says that
  /// the text changed and how long it is, never the text.
  final String id;
  final TextEditingController controller;
  final String? error;
  final ValueChanged<String>? onChanged, onSubmitted;
  final TextCapitalization capitals;
  final bool autofocus;

  @override
  State<InputField> createState() => _InputFieldState();
}

class _InputFieldState extends State<InputField> {
  final _focus = FocusNode();
  String _before = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      // One record for each visit to the field, when the cursor leaves.
      if (_focus.hasFocus) {
        _before = widget.controller.text;
      } else {
        final text = widget.controller.text;
        Telemetry.event('client.field.edited', {
          'field': widget.id,
          'length': text.length,
          'changed': text != _before,
        });
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ColumnLabel(widget.label),
        const SizedBox(height: 8),
        Semantics(
          textField: true,
          label: widget.label,
          child: Tap(
            id: widget.id,
            onTap: _focus.requestFocus,
            // A field is not a choice: the keyboard speaks for it.
            haptic: Haptic.none,
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: Ink.card,
                borderRadius: Corners.r16,
                border: Border.all(
                  width: 2,
                  color: error != null
                      ? Ink.error
                      : _focus.hasFocus
                      ? Ink.accent
                      : Ink.clear,
                ),
              ),
              child: EditableText(
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                style: Txt.row,
                cursorColor: Ink.accentBright,
                backgroundCursorColor: Ink.line,
                selectionColor: Ink.accentWash,
                textCapitalization: widget.capitals,
                autocorrect: false,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
              ),
            ),
          ),
        ),
        Appear(
          child: error == null
              ? null
              : Padding(
                  key: ValueKey(error),
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(error, style: Txt.small.tint(Ink.error)),
                  ),
                ),
        ),
      ],
    );
  }
}
