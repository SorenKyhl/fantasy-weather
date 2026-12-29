import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'model.dart';
import 'theme.dart';

const pill = BorderRadius.all(Radius.circular(999));

/// The place a city holds: RAIN, SNOW, TEMP, ANY WEATHER or SITS OUT.
class SlotTag extends StatelessWidget {
  const SlotTag(this.slot, {super.key, this.large = false, this.short = false});

  final Slot slot;
  final bool large;

  /// "ANY" where the column between two cities has no room for more.
  final bool short;

  @override
  Widget build(BuildContext context) => Container(
    height: large ? 22 : 20,
    padding: EdgeInsets.symmetric(horizontal: large ? 8 : 7),
    decoration: BoxDecoration(
      color: Ink.slot(slot),
      borderRadius: const BorderRadius.all(Radius.circular(6)),
    ),
    child: Center(
      widthFactor: 1,
      child: Text(
        (short && slot == Slot.flex ? 'Any' : slot.label).toUpperCase(),
        maxLines: 1,
        style: nunito(
          large ? 11 : 10,
          14,
          weight: 900,
          tracking: 0.08,
          color: slot == Slot.bench ? Ink.text : Ink.bar,
        ),
      ),
    ),
  );
}

/// One sentence for a place, shown on a tap of its tag.
String explain(League league, Slot slot) {
  String each(Metric metric, String unit) {
    final per = league.perPoint[metric];
    if (per == null) return '';
    var amount = per.toStringAsFixed(2);
    while (amount.endsWith('0')) {
      amount = amount.substring(0, amount.length - 1);
    }
    if (amount.endsWith('.')) amount = amount.substring(0, amount.length - 1);
    return '1 point for each $amount$unit';
  }

  return switch (slot) {
    Slot.rain => 'Rain: ${each(Metric.rain, ' in')}.',
    Slot.snow => 'Snow: ${each(Metric.snow, ' in')}.',
    Slot.temperature =>
      'Temp: ${each(Metric.temperature, '°F')} from normal, warm or cold.',
    Slot.flex => 'Any weather: this place takes the city’s best weather type.',
    Slot.bench => 'Sits out: this city scores no points.',
  };
}

/// A round button with one icon: back, expand, add.
class RoundButton extends StatelessWidget {
  const RoundButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.size = 36,
    this.color = Ink.card,
    this.ink = Ink.text,
  });

  final GameIcon icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final Color color, ink;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // The drawn circle is [size]. The target is 44.
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: GameIconView(icon, color: ink),
          ),
        ),
      ),
    ),
  );
}

/// A 54-point pill: teal for the one action, slate for the other.
class PillButton extends StatelessWidget {
  const PillButton(
    this.text, {
    super.key,
    required this.onTap,
    this.primary = true,
    this.height = 54,
  });

  final String text;
  final VoidCallback? onTap;
  final bool primary;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: text,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height < 54 ? 14 : 20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: primary ? Ink.teal : Ink.card,
          borderRadius: pill,
        ),
        child: Text(
          text,
          maxLines: 1,
          style: nunito(
            height < 54 ? 14 : 16,
            height < 54 ? 18 : 20,
            weight: 900,
            color: primary ? Ink.bar : Ink.text,
          ),
        ),
      ),
    ),
  );
}

/// A full-width row that opens something: text, then a chevron.
class LinkRow extends StatelessWidget {
  const LinkRow({
    super.key,
    required this.child,
    required this.label,
    required this.onTap,
    this.height = 44,
    this.padding = 10,
  });

  final Widget child;
  final String label;
  final VoidCallback onTap;
  final double height, padding;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: padding),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Ink.rule)),
        ),
        child: Row(
          children: [
            Expanded(child: child),
            const GameIconView(GameIcon.forward, color: Ink.dim),
          ],
        ),
      ),
    ),
  );
}

/// A small heading over a column of numbers.
class ColumnLabel extends StatelessWidget {
  const ColumnLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    maxLines: 1,
    style: nunito(10, 14, weight: 900, tracking: 0.08, color: Ink.dim),
  );
}

/// The league mark and name. Hold the mark for the review menu.
class LeagueTitle extends StatelessWidget {
  const LeagueTitle(this.league, {super.key, this.onLongPressMark, this.week});

  final League league;
  final VoidCallback? onLongPressMark;

  /// "Week 4", on This week only.
  final String? week;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: onLongPressMark,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Ink.teal,
                borderRadius: BorderRadius.all(Radius.circular(9)),
              ),
              child: Text(
                league.mark,
                style: nunito(12, 14, weight: 900, color: Ink.bar),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: IgnorePointer(
            child: Text(
              league.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nunito(18, 24, weight: 900),
            ),
          ),
        ),
        if (week != null)
          IgnorePointer(
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Ink.card,
                borderRadius: pill,
              ),
              child: Text(
                week!.toUpperCase(),
                style: nunito(
                  11,
                  14,
                  weight: 900,
                  tracking: 0.08,
                  color: Ink.soft,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
