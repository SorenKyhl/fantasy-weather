import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter/services.dart';

import 'presets.dart';
import 'result.dart';
import 'settings.dart';

/// A fixed group picker above the scroll view lets a thumb reach any setting
/// without moving the preview off screen.
class Editor extends StatefulWidget {
  const Editor({
    super.key,
    required this.settings,
    required this.size,
    required this.changed,
    required this.prepare,
  });
  final Settings settings;
  final Size size;
  final VoidCallback changed, prepare;

  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  Group group = Group.stage;
  Settings get s => widget.settings;
  Size get size => widget.size;

  void select(int index) =>
      setState(() => group = Group.values[index % Group.values.length]);

  Future<void> pickGroup() async {
    final result = await showCupertinoModalPopup<Group>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        actions: [
          for (final item in Group.values)
            CupertinoActionSheetAction(
              isDefaultAction: item == group,
              onPressed: () => Navigator.pop(context, item),
              child: Text(item.label),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (mounted && result != null) select(result.index);
  }

  @override
  Widget build(BuildContext context) {
    Widget arrow(int by) => Semantics(
      label: by > 0 ? 'Next group' : 'Previous group',
      child: CupertinoButton(
        minimumSize: const Size.square(44),
        padding: EdgeInsets.zero,
        onPressed: () => select(group.index + by),
        child: Icon(
          by > 0 ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left,
          size: 18,
          color: soft,
        ),
      ),
    );
    return Column(
      children: [
        Row(
          children: [
            arrow(-1),
            Expanded(
              child: CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: pickGroup,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(group.label, style: type(17, weight: FontWeight.w700)),
                    const SizedBox(width: 7),
                    const Icon(
                      CupertinoIcons.chevron_down,
                      size: 13,
                      color: soft,
                    ),
                  ],
                ),
              ),
            ),
            arrow(1),
          ],
        ),
        Expanded(
          child: ListView(
            key: ValueKey(group),
            padding: const EdgeInsets.only(bottom: 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              if (group == Group.stage) ..._stage(),
              if (group == Group.colour) ..._colour(),
              if (group == Group.touch) ..._touch(),
              if (group == Group.rendering) ..._rendering(),
              if (group == Group.sparks)
                _choice('Finish', WaveLook.values, s.look, (v) => s.look = v),
              for (final knob in Knob.values)
                if (knob.group == group)
                  _range(
                    knob.label,
                    s.values[knob]!,
                    knob.min,
                    knob.max,
                    (v) =>
                        s.values[knob] = knob.integer ? v.roundToDouble() : v,
                    integer: knob.integer,
                  ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _stage() {
    final box = s.boundsIn(size);
    return [
      _choice(
        'Direction',
        WaveType.values,
        s.type,
        (v) => s.use(WaveStyle(type: v)),
      ),
      _range('Corner radius', s.corner, 0, 72, (v) => s.corner = v),
      _toggle('Second view', s.two, (v) => s.two = v),
      _toggle('Live control', s.overlay, (v) => s.overlay = v),
      _toggle(
        'Custom source',
        s.bounds != null,
        (v) => s.bounds = v ? box : null,
      ),
      if (s.bounds != null) ...[
        _range(
          'Left',
          box.left,
          0,
          size.width - 44,
          (v) => s.bounds = Rect.fromLTWH(
            v,
            box.top,
            math.min(box.width, size.width - v),
            box.height,
          ),
        ),
        _range(
          'Top',
          box.top,
          0,
          size.height - 44,
          (v) => s.bounds = Rect.fromLTWH(
            box.left,
            v,
            box.width,
            math.min(box.height, size.height - v),
          ),
        ),
        _range(
          'Width',
          box.width,
          44,
          size.width,
          (v) => s.bounds = Rect.fromLTWH(
            math.min(box.left, size.width - v),
            box.top,
            v,
            box.height,
          ),
        ),
        _range(
          'Height',
          box.height,
          44,
          size.height,
          (v) => s.bounds = Rect.fromLTWH(
            box.left,
            math.min(box.top, size.height - v),
            box.width,
            v,
          ),
        ),
      ],
    ];
  }

  List<Widget> _touch() {
    final aim = s.aimIn(size) ?? s.boundsIn(size).center;
    return [
      _toggle(
        'Fixed touch point',
        s.aim != null,
        (v) => s.aim = v ? aim : null,
      ),
      if (s.aim != null) ...[
        _range(
          'Touch X',
          aim.dx,
          0,
          size.width,
          (v) => s.aim = Offset(v, aim.dy),
        ),
        _range(
          'Touch Y',
          aim.dy,
          0,
          size.height,
          (v) => s.aim = Offset(aim.dx, v),
        ),
      ],
      _toggle('Read pressure', s.pressure, (v) => s.pressure = v),
      _toggle(
        'Override pressure',
        s.force != null,
        (v) => s.force = v ? .5 : null,
      ),
      if (s.force != null)
        _range('Pressure', s.force!, 0, 1, (v) => s.force = v),
    ];
  }

  List<Widget> _colour() {
    final palette = s.palette;
    void update({Color? ahead, Color? behind, List<Color>? colors}) {
      s.palette = WavePalette(
        colors: colors ?? palette.colors,
        ahead: ahead ?? palette.ahead,
        behind: behind ?? palette.behind,
      );
      widget.changed();
    }

    return [
      _choice(
        'Surface',
        WaveAppearance.values,
        s.appearance,
        (v) => s.appearance = v,
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in palettes.entries)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              color: palette == entry.value ? stroke : card,
              onPressed: () {
                s.palette = entry.value;
                widget.changed();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(
                        colors: [
                          ...entry.value.colors,
                          entry.value.colors.first,
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(entry.key, style: type(13)),
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      _hex('Single hue', palette.colors.first, (v) {
        s.palette = WavePalette.single(v);
        widget.changed();
      }),
      _hex('Leading fringe', palette.ahead, (v) => update(ahead: v)),
      _hex('Trailing fringe', palette.behind, (v) => update(behind: v)),
      for (var i = 0; i < palette.colors.length; i++)
        _hex(
          'Stop ${i + 1}',
          palette.colors[i],
          (v) => update(colors: [...palette.colors]..[i] = v),
        ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          CupertinoButton(
            onPressed: palette.colors.length <= 1
                ? null
                : () => update(colors: [...palette.colors]..removeLast()),
            child: const Text('Remove stop'),
          ),
          CupertinoButton(
            onPressed: palette.colors.length >= 9
                ? null
                : () => update(colors: [...palette.colors, palette.ahead]),
            child: const Text('Add stop'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _rendering() => [
    _choice('Reduce Motion', WaveMotion.values, s.motion, (v) => s.motion = v),
    _choice('Refresh', WaveLive.values, s.live, (v) => s.live = v),
    _toggle('Capture views', s.capture, (v) => s.capture = v),
    _toggle('Prewarm', s.prewarm, (v) => s.prewarm = v),
    _toggle('Recapture on departure', s.recapture, (v) => s.recapture = v),
    _toggle('Automatic scale', s.scale == null, (v) => s.scale = v ? null : 1),
    if (s.scale != null) _range('Scale', s.scale!, .1, 3, (v) => s.scale = v),
    _toggle(
      'Device resolution',
      s.resolution == null,
      (v) => s.resolution = v ? null : 1,
    ),
    if (s.resolution != null)
      _range('Resolution', s.resolution!, .5, 4, (v) => s.resolution = v),
    CupertinoButton(
      onPressed: widget.prepare,
      child: const Text('Refresh snapshots'),
    ),
  ];

  Widget _hex(String label, Color value, ValueChanged<Color> set) {
    final hex = value.toARGB32().toRadixString(16).substring(2).toUpperCase();
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          Expanded(child: Text(label, style: type(15))),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(shape: BoxShape.circle, color: value),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 124,
            child: CupertinoTextField(
              key: ValueKey('$label-$hex'),
              placeholder: '#$hex',
              placeholderStyle: type(15, color: soft),
              padding: const EdgeInsets.all(12),
              style: type(15),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
              ],
              maxLength: 6,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (text) {
                if (text.length == 6) {
                  set(Color(0xff000000 | int.parse(text, radix: 16)));
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggle(String title, bool value, ValueChanged<bool> set) => SizedBox(
    height: 50,
    child: Row(
      children: [
        Expanded(child: Text(title, style: type(15))),
        Semantics(
          label: title,
          child: CupertinoSwitch(
            activeTrackColor: teal,
            value: value,
            onChanged: (v) {
              set(v);
              widget.changed();
            },
          ),
        ),
      ],
    ),
  );

  Widget _range(
    String title,
    double value,
    double min,
    double max,
    ValueChanged<double> set, {
    bool integer = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: type(15))),
            Text(
              value.toStringAsFixed(integer ? 0 : 2),
              style: type(14, color: bright),
            ),
          ],
        ),
        Semantics(
          label: title,
          child: SizedBox(
            width: double.infinity,
            height: 44,
            child: CupertinoSlider(
              min: min,
              max: max,
              value: value.clamp(min, max),
              divisions: integer ? (max - min).round() : null,
              activeColor: teal,
              onChanged: (v) {
                set(v);
                widget.changed();
              },
            ),
          ),
        ),
      ],
    ),
  );

  Widget _choice<T extends Enum>(
    String title,
    List<T> options,
    T value,
    ValueChanged<T> set,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: type(14, color: soft)),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: CupertinoSlidingSegmentedControl<T>(
            groupValue: value,
            thumbColor: stroke,
            backgroundColor: card,
            children: {
              for (final option in options)
                option: SizedBox(
                  height: 40,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        option.name[0].toUpperCase() + option.name.substring(1),
                        style: type(14),
                      ),
                    ),
                  ),
                ),
            },
            onValueChanged: (v) {
              if (v == null || v == value) return;
              set(v);
              widget.changed();
            },
          ),
        ),
      ],
    ),
  );
}
