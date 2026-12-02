import 'package:flutter/material.dart';

import '../../data/db.dart' show ExpenseCategory;
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';

/// A new category starts with the label emoji, and on the first color no
/// category has yet ([CategoryColor.firstFree]).
const String newCategoryEmoji = '\u{1F3F7}️';

/// "Amber", or "Custom" for a color outside the palette.
String colorName(int argb) => CategoryColor.fromArgb(argb)?.label ?? 'Custom';

/// What the line under the swatches says when nobody else has the color.
const String colorFreeLine = 'No other category uses this color';

/// "Also used by Shopping", "... by Shopping and Gifts", "... by Shopping,
/// Gifts and Gym"; with more than three, the first three and a count. Null
/// when [names] is empty.
String? colorOwnersLine(List<String> names) {
  if (names.isEmpty) return null;
  if (names.length == 1) return 'Also used by ${names.first}';
  if (names.length <= 3) {
    final head = names.sublist(0, names.length - 1).join(', ');
    return 'Also used by $head and ${names.last}';
  }
  final more = names.length - 3;
  return 'Also used by ${names.take(3).join(', ')} and $more more';
}

/// The live preview tile of the form: 56 px, radius 18, a 28 px emoji and
/// a 16 px colour dot.
class CategoryPreviewTile extends StatelessWidget {
  const CategoryPreviewTile({
    super.key,
    required this.emoji,
    required this.color,
  });

  final String emoji;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const dot = 16.0;
    const ring = 2.5;
    return ExcludeSemantics(
      child: SizedBox(
        width: 56,
        height: 56,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.tile,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(emoji, style: AppText.emoji.copyWith(fontSize: 28)),
            ),
            Positioned(
              right: -3 - ring,
              bottom: -3 - ring,
              child: Container(
                width: dot + ring * 2,
                height: dot + ring * 2,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.surface,
                  shape: BoxShape.circle,
                ),
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every chart color as a swatch, wrapped in rows (six to a row on a phone),
/// with the line under them that says who else uses the chosen one.
///
/// A swatch is a 34 px circle in a 44 px tap area. The chosen one has a ring
/// in its own color, a gap, and a tick. A color that other categories
/// already use shows the first one's emoji on it; it can still be picked.
/// [takenBy] maps a color (ARGB) to the categories that use it, leaving out
/// the category being edited.
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({
    super.key,
    required this.value,
    required this.onChanged,
    this.takenBy = const <int, List<ExpenseCategory>>{},
  });

  final int value;
  final ValueChanged<CategoryColor> onChanged;
  final Map<int, List<ExpenseCategory>> takenBy;

  static const double _cell = 44;
  static const double _dot = 34;

  Widget _swatch(BuildContext context, CategoryColor color) {
    final c = context.colors;
    final fill = color.forBrightness(Theme.of(context).brightness);
    // The tick is dark ink on the dark theme's bright swatches; a light
    // theme's deeper swatches read better with a white one.
    final tick =
        c.brightness == Brightness.light && fill.computeLuminance() < 0.3
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF0B1517);
    final selected = color.argb == value;
    final owners = takenBy[color.argb] ?? const <ExpenseCategory>[];
    final line = colorOwnersLine([for (final o in owners) o.name]);
    final Widget dot;
    if (selected) {
      dot = Container(
        width: _dot,
        height: _dot,
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
        padding: const EdgeInsets.all(2),
        child: Container(
          decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
          padding: const EdgeInsets.all(2.5),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Symbols.check_rounded,
              size: 18,
              color: tick,
            ),
          ),
        ),
      );
    } else {
      dot = Container(
        key: owners.isEmpty ? null : ValueKey<String>('taken-${color.name}'),
        width: _dot,
        height: _dot,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
        child: owners.isEmpty
            ? null
            : ExcludeSemantics(
                child: Text(
                  owners.first.emoji,
                  style: AppText.emoji.copyWith(fontSize: 16),
                ),
              ),
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      label: color.label,
      hint: line,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(color),
        child: SizedBox(
          width: _cell,
          height: _cell,
          child: Center(child: dot),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final names = [for (final o in takenBy[value] ?? const <ExpenseCategory>[]) o.name];
    final owners = colorOwnersLine(names);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final perRow = (box.maxWidth / _cell).floor().clamp(1, 99);
            final all = CategoryColor.values;
            return Column(
              children: [
                for (var start = 0; start < all.length; start += perRow)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = start; i < start + perRow; i++)
                        if (i < all.length)
                          _swatch(context, all[i])
                        else
                          const SizedBox(width: _cell, height: _cell),
                    ],
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Text(
          owners ?? colorFreeLine,
          style: AppText.body.copyWith(
            color: owners == null ? c.text3 : c.text2,
          ),
        ),
      ],
    );
  }
}
