/// The pieces of Occasions that more than one screen shows: the quiet line
/// of a row, an occasion's row in a list, and the "Occasions" card of Home.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../data/db.dart';
import '../../router.dart';
import '../../state/occasions.dart';
import '../../state/providers.dart';
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import '../home/home_state.dart';
import 'occasion_logic.dart';

/// The quiet second line of an occasion's row, with figures that line up.
/// [strong] is drawn first, in the accent ("Open").
class OccasionSub extends StatelessWidget {
  const OccasionSub(this.text, {super.key, this.strong});

  final String text;
  final String? strong;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Text.rich(
      TextSpan(
        children: [
          if (strong != null)
            TextSpan(
              text: strong,
              style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
            ),
          if (strong != null && text.isNotEmpty) const TextSpan(text: ' · '),
          TextSpan(text: text),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppText.tabular(AppText.sub).copyWith(color: c.text3),
    );
  }
}

/// One occasion in a list (All occasions, a group's page): its emoji and
/// name, when it was (and, once finished, how many expenses), and what it
/// cost. A tap opens it. An open one's line starts with "Open" unless
/// [markOpen] is false (the card around it already says so).
class OccasionListRow extends ConsumerWidget {
  const OccasionListRow({super.key, required this.occasion, required this.divider, this.markOpen = true});

  final Pocket occasion;
  final bool divider;
  final bool markOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = occasion;
    final fmt = ref.watch(amountFormatProvider);
    final today = ref.watch(todayProvider);
    final total = ref.watch(placeTotalsProvider.select((t) => t.value?[o.id] ?? 0));
    final count = ref.watch(pocketExpenseCountsProvider.select((t) => t.value?[o.id] ?? 0));
    final span = ref.watch(placeSpansProvider.select((t) => t.value?[o.id]));
    final open = o.finishedAt == null;
    final when = occasionWhen(first: span?.first, last: span?.last, today: today, open: open);
    final amount = fmt.format(total);
    // An open one says when; a finished one also says how much is in it.
    final note = open || count == 0 ? when : '$when · ${expenseCount(count, fmt)}';
    return ListRow(
      leading: EmojiTile(emoji: o.emoji),
      title: o.name,
      subtitleWidget: OccasionSub(note, strong: open && markOpen ? 'Open' : null),
      trailingText: amount,
      divider: divider,
      semanticLabel: '${o.name}, ${open ? 'open, ' : ''}$note, $amount',
      onTap: () => unawaited(context.push(Routes.occasion(o.id))),
    );
  }
}

/// "Occasions": the card at the top of Home while an occasion is open, in
/// whichever pocket Home shows. A row opens the occasion; its Add pill adds
/// an expense straight into it. Nothing at all when none is open.
class OccasionsCard extends ConsumerWidget {
  const OccasionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(openOccasionsProvider);
    if (open.isEmpty) return const SizedBox.shrink();
    final groups = ref.watch(occasionGroupsProvider).value ?? const <OccasionGroup>[];
    final totals = ref.watch(placeTotalsProvider).value ?? const <int, int>{};
    final hidden = ref.watch(homeTotalHiddenProvider);
    final fmt = ref.watch(amountFormatProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: BandCard(
        title: 'Occasions',
        icon: Symbols.local_activity_rounded,
        trailingText: '${open.length} open',
        child: Padding(
          padding: BandCard.listPadding,
          child: Column(
            children: [
              for (var i = 0; i < open.length; i++)
                _OpenOccasionRow(
                  occasion: open[i],
                  note: occasionSoFar(
                    group: occasionGroupName(groups, open[i]),
                    total: totals[open[i].id] ?? 0,
                    format: fmt,
                    mask: hidden ? maskedAmount : null,
                  ),
                  divider: i < open.length - 1,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenOccasionRow extends StatelessWidget {
  const _OpenOccasionRow({required this.occasion, required this.note, required this.divider});

  final Pocket occasion;
  final String note;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return ListRow(
      leading: EmojiTile(emoji: occasion.emoji),
      title: occasion.name,
      subtitleWidget: OccasionSub(note),
      trailing: Pill(
        label: 'Add',
        tone: PillTone.accent,
        leading: Icon(Symbols.add_rounded, size: 18, color: context.colors.onFill),
        semanticLabel: 'Add an expense to ${occasion.name}',
        onTap: () => unawaited(context.push(Routes.add(pocket: occasion.id))),
      ),
      divider: divider,
      semanticLabel: '${occasion.name}, $note',
      onTap: () => unawaited(context.push(Routes.occasion(occasion.id))),
    );
  }
}
