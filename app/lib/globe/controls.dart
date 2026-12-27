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
