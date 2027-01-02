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
    this.record = false,
    this.trailing,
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

  /// True where the record may hold the text itself: a name that the
  /// person shows to the league. Never a code and never a password.
  final bool record;

  /// A small button at the right edge, inside the field: another name.
  final Widget? trailing;

  @override
  State<InputField> createState() => _InputFieldState();
}

class _InputFieldState extends State<InputField> {
  final _focus = FocusNode();

  // The text at the last record, and at the start.
  String _said = '';

  // The cursor came into the field, and no record of this visit exists.
  bool _fresh = false;

  // One record when the cursor leaves the field, when the keyboard's
  // action sends it, and when the page goes on with a text that no record
  // has yet: a tap on the page's button does not move the cursor.
  void _say(String by) {
    final text = widget.controller.text;
    // Nothing new since the last record of this visit: the keyboard's
    // action spoke already when the cursor leaves after it.
    if (text == _said && (by == 'leave' || !_fresh)) return;
    _fresh = false;
    Telemetry.event('client.field.edited', {
      'field': widget.id,
      'length': text.length,
      'changed': text != _said,
      'by': by,
      if (widget.record) 'value': text,
    });
    _said = text;
  }

  @override
  void initState() {
    super.initState();
    _said = widget.controller.text;
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _fresh = true;
      } else {
        _say('blur');
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _say('leave');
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
              padding: EdgeInsets.only(
                left: 16,
                right: widget.trailing == null ? 16 : 4,
              ),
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
              child: Row(
                children: [
                  Expanded(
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
                      onSubmitted: (text) {
                        _say('submit');
                        widget.onSubmitted?.call(text);
                      },
                    ),
                  ),
                  ?widget.trailing,
                ],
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
