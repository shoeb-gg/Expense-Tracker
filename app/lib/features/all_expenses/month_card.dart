import 'package:flutter/material.dart';

import '../../theme/symbols.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import '../add/add_styles.dart';

/// The accent month card of All expenses and a category's budget page:
/// round arrows to the months on either side, and between them the month,
/// its total and a [note] under it. The middle opens the month pop-up.
class MonthCard extends StatelessWidget {
  const MonthCard({
    super.key,
    required this.label,
    required this.total,
    required this.note,
    required this.onPrevious,
    required this.onNext,
    required this.onLabel,
  });

  /// "October 2026".
  final String label;

  /// The total, formatted.
  final String total;
  final String note;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      decoration: BoxDecoration(color: c.accentFill, borderRadius: BorderRadius.circular(24)),
      child: Row(
        children: [
          MonthArrow(icon: Symbols.chevron_left_rounded, label: 'Previous month', onTap: onPrevious),
          Expanded(
            child: Semantics(
              button: true,
              liveRegion: true,
              label: 'Choose month, $label: $total, $note',
              // The tap is named here too: excludeSemantics hides the
              // detector's own from screen readers.
              onTap: onLabel,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onLabel,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: boardText(15, 20, FontWeight.w700, color: c.onFillDim),
                      ),
                      const SizedBox(height: 2),
                      FitTitle(total, style: boardText(36, 44, FontWeight.w800, letterSpacing: -0.8, color: c.onFill)),
                      const SizedBox(height: 2),
                      FitTitle(note, style: boardText(13.5, 20, FontWeight.w600, tabular: true, color: c.onFillDim)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          MonthArrow(icon: Symbols.chevron_right_rounded, label: 'Next month', onTap: onNext),
        ],
      ),
    );
  }
}

/// A round month arrow on the accent card (Calendar's own).
class MonthArrow extends StatelessWidget {
  const MonthArrow({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      color: c.onFill,
      borderRadius: BorderRadius.circular(20),
      semanticLabel: label,
      child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 24, color: c.accentFill)),
    );
  }
}
