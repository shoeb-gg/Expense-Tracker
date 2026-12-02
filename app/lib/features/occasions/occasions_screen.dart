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
import 'occasion_logic.dart';
import 'occasion_parts.dart';

/// Occasions (`/occasions`): every occasion, group by group ("Tour",
/// "Gifts"), the open ones first, with what each cost. A row opens the
/// occasion. "New occasion" floats at the bottom.
class OccasionsScreen extends ConsumerWidget {
  const OccasionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final occasions = ref.watch(occasionsProvider).value;
    final groups = ref.watch(occasionGroupsProvider).value ?? const <OccasionGroup>[];
    final totals = ref.watch(placeTotalsProvider).value ?? const <int, int>{};
    final counts = ref.watch(pocketExpenseCountsProvider).value ?? const <int, int>{};
    final spans = ref.watch(placeSpansProvider).value ?? const <int, DaySpan>{};
    final fmt = ref.watch(amountFormatProvider);
    final today = ref.watch(todayProvider);

    /// The occasions of [group]: the open ones first, each the newest first.
    List<Pocket> of(OccasionGroup group) {
      final mine = [
        for (final o in occasions ?? const <Pocket>[])
          if (o.groupId == group.id) o,
      ];
      return [
        for (final o in mine)
          if (o.finishedAt == null) o,
        for (final o in mine)
          if (o.finishedAt != null) o,
      ];
    }

    Widget row(Pocket o, {required bool divider}) {
      final open = o.finishedAt == null;
      final count = counts[o.id] ?? 0;
      final span = spans[o.id];
      final when = occasionWhen(first: span?.first, last: span?.last, today: today, open: open);
      final amount = fmt.format(totals[o.id] ?? 0);
      // An open one says when; a finished one also says how much is in it.
      final note = open || count == 0 ? when : '$when · ${expenseCount(count, fmt)}';
      return ListRow(
        leading: EmojiTile(emoji: o.emoji),
        title: o.name,
        subtitleWidget: OccasionSub(note, strong: open ? 'Open' : null),
        trailingText: amount,
        divider: divider,
        semanticLabel: '${o.name}, ${open ? 'open, ' : ''}$note, $amount',
        onTap: () => unawaited(context.push(Routes.occasion(o.id))),
      );
    }

    final cards = <Widget>[
      for (final g in groups)
        if (of(g) case final items when items.isNotEmpty)
          BandCard(
            title: g.name,
            trailingText: '${fmt.format(items.fold<int>(0, (sum, o) => sum + (totals[o.id] ?? 0)))} in all',
            child: Padding(
              padding: BandCard.listPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) row(items[i], divider: i < items.length - 1),
                ],
              ),
            ),
          ),
    ];

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubHeader(title: 'Occasions'),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(16, 2, 16, FadeDock.listRoom(context)),
                        children: [
                          if (occasions != null && cards.isEmpty)
                            const MessageCard(
                              icon: Symbols.local_activity_rounded,
                              title: 'No occasions yet',
                              message: 'Tap New occasion for a trip, a wedding gift and the like.',
                            ),
                          for (var i = 0; i < cards.length; i++) ...[
                            if (i > 0) const SizedBox(height: 12),
                            cards[i],
                          ],
                          if (occasions != null) ...[
                            const SizedBox(height: 12),
                            BandCard(
                              title: 'How occasions work',
                              bodyPadding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                              child: Text(
                                'An occasion holds one-time spending, like a trip or '
                                'a wedding gift. It stays out of your monthly total '
                                'and your budgets, and shows in All expenses.',
                                style: AppText.body.copyWith(color: c.text2),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: FadeDock(
                      child: PrimaryButton(
                        label: 'New occasion',
                        icon: Symbols.add_rounded,
                        iconSize: 22,
                        glow: true,
                        onPressed: () => unawaited(context.push(Routes.newOccasion)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
