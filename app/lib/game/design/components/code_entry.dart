import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design.dart';

/// Where a person types an invite code: one box for each character. The
/// keyboard gives capitals, and the field keeps only the characters that a
/// code can have, in capitals, whatever is typed or pasted. [onDone] comes
/// when the last box is full.
class CodeEntry extends StatefulWidget {
  const CodeEntry({
    super.key,
    required this.id,
    required this.controller,
    required this.length,
    required this.alphabet,
    this.error,
    this.onChanged,
    this.onDone,
    this.autofocus = true,
  });

  /// The field's name in the record. The record never has the code.
  final String id;
  final TextEditingController controller;
  final int length;

  /// Every character that a code can have, in capitals.
  final String alphabet;

  /// What to change, in a sentence under the boxes.
  final String? error;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onDone;
  final bool autofocus;

  /// What of [text] a code can hold: capitals, its own characters, its
  /// length.
  static String clean(String text, String alphabet, int length) {
    final kept = [
      for (final letter in text.toUpperCase().split(''))
        if (alphabet.contains(letter)) letter,
    ];
    return kept.take(length).join();
  }

  @override
  State<CodeEntry> createState() => _CodeEntryState();
}

class _CodeEntryState extends State<CodeEntry> {
  final _focus = FocusNode();
  String _said = '';

  void _say(String by) {
    final text = widget.controller.text;
    if (text == _said) return;
    _said = text;
    Telemetry.event('client.field.edited', {
      'field': widget.id,
      'length': text.length,
      'changed': true,
      'by': by,
    });
  }

  @override
  void initState() {
    super.initState();
    _said = widget.controller.text;
    _focus.addListener(() {
      if (!_focus.hasFocus) _say('blur');
      setState(() {});
    });
    widget.controller.addListener(_changed);
    // The keyboard is up when the page comes, also when the page before
    // had the cursor (a plain autofocus gives way to that one).
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _say('leave');
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.controller.text;
    final error = widget.error;
    return Column(
      children: [
        Semantics(
          textField: true,
          label: 'Invite code, ${widget.length} characters',
          child: Tap(
            id: widget.id,
            onTap: _focus.requestFocus,
            // A field is not a choice: the keyboard speaks for it.
            haptic: Haptic.none,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CodeBoxes(
                  code: code,
                  length: widget.length,
                  active: _focus.hasFocus && code.length < widget.length
                      ? code.length
                      : null,
                  error: error != null,
                ),
                // The field itself is not seen: the boxes show its text.
                Positioned.fill(
                  child: Opacity(
                    opacity: 0,
                    child: EditableText(
                      controller: widget.controller,
                      focusNode: _focus,
                      style: Txt.row,
                      cursorColor: Ink.clear,
                      backgroundCursorColor: Ink.clear,
                      showCursor: false,
                      rendererIgnoresPointer: true,
                      textCapitalization: TextCapitalization.characters,
                      keyboardType: TextInputType.text,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [
                        TextInputFormatter.withFunction((before, after) {
                          final text = CodeEntry.clean(
                            after.text,
                            widget.alphabet,
                            widget.length,
                          );
                          // A character that no code has: a tick says no.
                          if (text.length == before.text.length &&
                              after.text.length > before.text.length) {
                            Haptics.play(Haptic.warning);
                          }
                          return TextEditingValue(
                            text: text,
                            selection: TextSelection.collapsed(
                              offset: text.length,
                            ),
                          );
                        }),
                      ],
                      onChanged: (text) {
                        widget.onChanged?.call(text);
                        if (text.length == widget.length) {
                          _say('complete');
                          widget.onDone?.call(text);
                        }
                      },
                      onSubmitted: (text) {
                        _say('submit');
                        widget.onDone?.call(text);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Appear(
          child: error == null
              ? null
              : Padding(
                  key: ValueKey(error),
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: Txt.small.tint(Ink.error),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
