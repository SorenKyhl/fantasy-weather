import 'package:flutter/widgets.dart';

import '../design.dart';

/// A heading and a short paragraph on a card.
class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.title, required this.body});

  final String title, body;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(16),
    decoration: const BoxDecoration(
      color: Ink.panel,
      borderRadius: Corners.r20,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Txt.leadBlack),
        const SizedBox(height: 4),
        Text(body, style: Txt.bodySoft.tint(Ink.soft)),
      ],
    ),
  );
}
