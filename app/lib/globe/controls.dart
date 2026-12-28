import 'package:cupertino_ui/cupertino_ui.dart';

const teal = Color(0xff00ceb8);
const mint = Color(0xff3be6d2);
const white = Color(0xfff9fbff);
const secondary = Color(0xffacbacf);
const navy = Color(0xff151c2b);
const raised = Color(0xff262f40);
const border = Color(0x22ffffff);

TextStyle label(
  double size, {
  Color color = white,
  bool number = false,
  int weight = 800,
}) => TextStyle(
  fontFamily: number ? 'Inter' : 'Nunito',
  fontSize: size,
  height: 1.22,
  fontVariations: [FontVariation.weight(weight.toDouble())],
  fontFeatures: number ? const [FontFeature.tabularFigures()] : null,
  color: color,
);

class RoundButton extends StatelessWidget {
  const RoundButton(
    this.caption,
    this.icon,
    this.action, {
    super.key,
    this.filled = true,
    this.size = 21,
  });

  final String caption;
  final IconData icon;
  final VoidCallback action;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) => CupertinoButton(
    onPressed: action,
    padding: EdgeInsets.zero,
    child: Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: filled
          ? BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xbf111824),
              border: Border.all(color: border, width: 0.75),
            )
          : null,
      child: Icon(icon, color: white, size: size, semanticLabel: caption),
    ),
  );
}

class GlobePicker<T extends Object> extends StatelessWidget {
  const GlobePicker({
    super.key,
    required this.current,
    required this.values,
    required this.title,
    required this.text,
    required this.onChanged,
    this.icon,
    this.tint,
  });

  final T current;
  final List<T> values;
  final String title;
  final String Function(T) text;
  final IconData Function(T)? icon;
  final Color? tint;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: title,
      child: CupertinoSlidingSegmentedControl<T>(
        padding: const EdgeInsets.all(3),
        backgroundColor: const Color(0xf2141c2c),
        thumbColor: tint ?? const Color(0xff35435b),
        groupValue: current,
        onValueChanged: (value) {
          if (value != null) onChanged(value);
        },
        children: {for (final item in values) item: _item(item)},
      ),
    );
  }

  Widget _item(T item) {
    final color = current == item
        ? (tint != null ? const Color(0xff061427) : white)
        : secondary;
    return SizedBox(
      height: 40,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon!(item), size: 15, color: color),
                const SizedBox(width: 4),
              ],
              Text(text(item), style: label(14, color: color, weight: 850)),
            ],
          ),
        ),
      ),
    );
  }
}
