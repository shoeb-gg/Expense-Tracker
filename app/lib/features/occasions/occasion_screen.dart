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
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import '../add/add_styles.dart';
import '../charts/chart_parts.dart';
import '../expense/row_actions.dart';
import '../home/home_list.dart';
import '../home/home_state.dart';
import 'occasion_logic.dart';

/// Every day there is: the range of an occasion's expenses.
const int _allDays = 1 << 30;

/// One occasion (`/occasion/:id`): what it cost, by category and day by day.
/// "Add expense" adds straight into it; "Finish" takes it off Home and Add
/// expense (its expenses stay), and a finished one has "Open again".
class OccasionScreen extends ConsumerWidget {
  const OccasionScreen({super.key, required this.occasionId});

  final int occasionId;

  Future<void> _finish(BuildContext context, WidgetRef ref, Pocket occasion) async {
    final ok = await showAppDialog(
      context,
      title: 'Finish ${occasion.name}?',
      boldLine: 'It leaves Home and Add expense.',
      quietLine: 'Its expenses stay. You can open it again any time.',
      cancelLabel: 'Not yet',
      actionLabel: 'Finish',
    );
    if (!ok) return;
    await ref.read(occasionsRepoProvider).finish(occasion.id);
    if (context.mounted) showToast(context, '${occasion.name} is finished');
  }

  Future<void> _reopen(BuildContext context, WidgetRef ref, Pocket occasion) async {
    await ref.read(occasionsRepoProvider).reopen(occasion.id);
    if (context.mounted) showToast(context, '${occasion.name} is open again');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final loaded = ref.watch(occasionsProvider).hasValue;
    final occasion = ref.watch(occasionProvider(occasionId));
    if (occasion == null) {
      return Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SubHeader(title: 'Occasion'),
              if (loaded)
                const Expanded(
                  child: NotFoundCard(thing: 'Occasion', icon: Symbols.local_activity_rounded),
                ),
            ],
          ),
        ),
      );
    }

    final groups = ref.watch(occasionGroupsProvider).value ?? const <OccasionGroup>[];
    final group = occasionGroupName(groups, occasion);
    final fmt = ref.watch(amountFormatProvider);
    final today = ref.watch(todayProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final expenses = ref
        .watch(expensesInRangeProvider((pocketId: occasion.id, from: 0, to: _allDays)))
        .value;
    final open = occasion.finishedAt == null;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubHeader(
              title: occasion.name,
              subtitle: group.isEmpty ? null : group,
              sideWidth: 48,
              trailing: RoundIconButton(
                icon: Symbols.edit_rounded,
                semanticLabel: 'Edit occasion',
                onTap: () => unawaited(context.push(Routes.editOccasion(occasion.id))),
              ),
            ),
            Expanded(
              child: expenses == null
                  ? const SizedBox.shrink()
                  : _OccasionBody(
                      occasion: occasion,
                      expenses: expenses,
                      today: today,
                      format: fmt,
                      categories: categories,
                      onRow: (e, rowContext, {required held}) =>
                          unawaited(onExpenseRow(context, ref, e, rowContext, held: held, ring: false)),
                    ),
            ),
            // Docked like Edit and Delete on an expense: adding to it, and
            // finishing it, are always in view.
            DockedBar(
              padding: DockedBar.twoButtonPadding,
              child: open
                  ? Row(
                      children: [
                        Expanded(
                          child: PrimaryButton(
                            label: 'Add expense',
                            icon: Symbols.add_rounded,
                            onPressed: () => unawaited(context.push(Routes.add(pocket: occasion.id))),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PrimaryButton(
                            label: 'Finish',
                            icon: Symbols.flag_rounded,
                            tone: ButtonTone.quiet,
                            onPressed: () => unawaited(_finish(context, ref, occasion)),
                          ),
                        ),
                      ],
                    )
                  : PrimaryButton(
                      label: 'Open again',
                      icon: Symbols.restart_alt_rounded,
                      tone: ButtonTone.quiet,
                      onPressed: () => unawaited(_reopen(context, ref, occasion)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The scrolling part: the total, the categories, then a card per day.
class _OccasionBody extends StatelessWidget {
  const _OccasionBody({
    required this.occasion,
    required this.expenses,
    required this.today,
    required this.format,
    required this.categories,
    required this.onRow,
  });

  final Pocket occasion;

  /// Every expense of the occasion, the newest first.
  final List<Expense> expenses;
  final int today;
  final AmountFormat format;
  final Map<int, ExpenseCategory> categories;
  final ExpenseRowAction onRow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final open = occasion.finishedAt == null;
    final total = totalOf(expenses);
    final byCategory = <int, int>{};
    for (final e in expenses) {
      byCategory[e.categoryId] = (byCategory[e.categoryId] ?? 0) + e.amount;
    }
    // The biggest first; equal ones in the order of the Categories list.
    final ranked = byCategory.entries.toList()
      ..sort((a, b) {
        final byAmount = b.value.compareTo(a.value);
        if (byAmount != 0) return byAmount;
        return (categories[a.key]?.sortOrder ?? 0).compareTo(categories[b.key]?.sortOrder ?? 0);
      });
    final status = occasionStatusLine(
      occasion: occasion,
      first: expenses.isEmpty ? null : expenses.last.day,
      last: expenses.isEmpty ? null : expenses.first.day,
      count: expenses.length,
      today: today,
      format: format,
    );
    final caption = open ? 'Spent so far' : 'Spent on this occasion';
    final amount = format.format(total);

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView(
        padding: const EdgeInsets.only(top: 2, bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Semantics(
              container: true,
              label: '$caption: $amount. $status',
              child: ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  decoration: BoxDecoration(color: c.accentFill, borderRadius: BorderRadius.circular(24)),
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.onFill, borderRadius: BorderRadius.circular(20)),
                        child: Text(occasion.emoji, style: emojiText(32)),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        caption,
                        textAlign: TextAlign.center,
                        style: boardText(15, 20, FontWeight.w700, color: c.onFillDim),
                      ),
                      const SizedBox(height: 2),
                      FitTitle(
                        amount,
                        style: boardText(40, 48, FontWeight.w800, letterSpacing: -0.8, color: c.onFill),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        status,
                        textAlign: TextAlign.center,
                        style: boardText(13.5, 20, FontWeight.w600, tabular: true, color: c.onFillDim),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (expenses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: MessageCard(
                icon: Symbols.receipt_long_rounded,
                title: 'Nothing here yet',
                message: open ? 'Tap Add expense for the first one.' : 'Open it again to add an expense.',
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BandCard(
                title: 'By category',
                trailingText: categoryCount(ranked.length),
                child: Padding(
                  padding: BandCard.listPadding,
                  child: Column(
                    children: [
                      for (var i = 0; i < ranked.length; i++)
                        ShareRow(
                          emoji: categories[ranked[i].key]?.emoji ?? '',
                          name: categories[ranked[i].key]?.name ?? '',
                          color: switch (categories[ranked[i].key]) {
                            final category? => context.categoryColor(category.color),
                            null => c.accent,
                          },
                          amount: format.format(ranked[i].value),
                          share: '${(total == 0 ? 0 : ranked[i].value * 100 / total).toStringAsFixed(1)}%',
                          fraction: ranked.first.value == 0 ? 0 : ranked[i].value / ranked.first.value,
                          divider: i < ranked.length - 1,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          for (final g in groupByDay(expenses))
            DayCard(group: g, today: today, format: format, categories: categories, onRow: onRow),
        ],
      ),
    );
  }
}
