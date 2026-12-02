import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/days.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../router.dart';
import '../../state/occasions.dart';
import '../../state/pocket_line.dart';
import '../../state/providers.dart';
import '../../theme/symbols.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import '../add/add_styles.dart';
import '../charts/chart_parts.dart';
import '../expense/row_actions.dart';
import '../home/home_list.dart';
import '../home/home_state.dart';
import 'all_expenses_logic.dart';

/// All expenses (`/all`, behind the Insights tab): one month of spending
/// from every pocket and every occasion together. The month card has the
/// total with everything counted; "Where it went" splits it by pocket and
/// occasion; then every expense day by day, each one saying where it belongs
/// when that is not plain (an occasion's, or any once there are two pockets).
///
/// The arrows, a swipe and the month's name (it opens the month pop-up)
/// change the month; "This month" in the header comes back in one tap.
class AllExpensesScreen extends ConsumerStatefulWidget {
  const AllExpensesScreen({super.key});

  @override
  ConsumerState<AllExpensesScreen> createState() => _AllExpensesScreenState();
}

class _AllExpensesScreenState extends ConsumerState<AllExpensesScreen> {
  /// The month shown; null follows today's month (also past midnight on the
  /// last day of a month).
  YearMonth? _month;
  YearMonth? _lastMonth;
  bool _forward = true;

  YearMonth get _thisMonth => yearMonthOfDay(ref.read(todayProvider));

  void _show(YearMonth month) => setState(() => _month = month == _thisMonth ? null : month);

  void _step(int delta) => _show(stepMonth(_month ?? _thisMonth, delta));

  void _onSwipe(SwipeEvent e) {
    if (e.axis != Axis.horizontal) return;
    _step(e.next ? 1 : -1);
  }

  Future<void> _pickMonth() async {
    final shown = _month ?? _thisMonth;
    final picked = await showMonthPicker(context, year: shown.year, month: shown.month);
    if (picked == null || !mounted) return;
    _show((year: picked.$1, month: picked.$2));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = ref.watch(todayProvider);
    final thisMonth = yearMonthOfDay(today);
    final month = _month ?? thisMonth;

    final last = _lastMonth;
    if (last != null && last != month) {
      _forward = monthIndex(month) > monthIndex(last);
    }
    _lastMonth = month;

    final expenses = ref
        .watch(
          allExpensesInRangeProvider((
            from: monthStart(month.year, month.month),
            to: monthEnd(month.year, month.month),
          )),
        )
        .value;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // "This month" sits at the right of the header, where Charts has
            // it: one tap back from any month, and clear of the month card.
            PageHeader(
              title: 'All expenses',
              actions: [
                NowPill(
                  visible: month != thisMonth,
                  label: 'This month',
                  semanticLabel: 'Back to this month',
                  onTap: () => _show(thisMonth),
                ),
              ],
            ),
            Expanded(
              child: SwipeArea(
                onSwipe: _onSwipe,
                child: Builder(
                  builder: (inner) => SlideSwitcher(
                    pageKey: month,
                    forward: _forward,
                    child: expenses == null
                        ? const SizedBox.expand()
                        : _MonthPage(
                            month: month,
                            current: month == thisMonth,
                            expenses: expenses,
                            onPrevious: () => _step(-1),
                            onNext: () => _step(1),
                            onMonth: () {
                              if (SwipeArea.swipedRecently(inner)) return;
                              unawaited(_pickMonth());
                            },
                          ),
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

/// One month: the total, where it went, and a card per day.
class _MonthPage extends ConsumerWidget {
  const _MonthPage({
    required this.month,
    required this.current,
    required this.expenses,
    required this.onPrevious,
    required this.onNext,
    required this.onMonth,
  });

  final YearMonth month;

  /// Whether [month] is today's.
  final bool current;

  /// Every expense of the month, from all pockets and occasions.
  final List<Expense> expenses;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(amountFormatProvider);
    final today = ref.watch(todayProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final pockets = ref.watch(pocketsProvider).value ?? const <Pocket>[];
    final places = ref.watch(placesProvider).value ?? const <int, Pocket>{};
    final groups = ref.watch(occasionGroupsProvider).value ?? const <OccasionGroup>[];

    final total = totalOf(expenses);
    final shares = placeShares(expenses, pockets: pockets, places: places);
    final biggest = shares.fold<int>(0, (max, s) => s.total > max ? s.total : max);
    final severalPockets = pockets.length >= 2;

    // An occasion's expense always says so; a pocket's only once there is
    // more than one pocket to tell apart.
    String? tagOf(Expense e) {
      final place = places[e.pocketId];
      if (place == null) return null;
      return place.groupId != null || severalPockets ? pocketLabel(place) : null;
    }

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _MonthCard(
              label: monthYear(month.year, month.month),
              total: fmt.format(total),
              note: expenses.isEmpty ? 'Nothing spent' : '${expenseCount(expenses.length, fmt)}, everything counted',
              onPrevious: onPrevious,
              onNext: onNext,
              onLabel: onMonth,
            ),
          ),
          if (expenses.isEmpty)
            EmptyMonthCard(
              title: 'Nothing spent in ${monthName(month.month)}',
              message: current ? 'Tap + to add an expense.' : 'Swipe or pick another month.',
            )
          else ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BandCard(
                title: 'Where it went',
                trailingText: placesLine(shares),
                child: Padding(
                  padding: BandCard.listPadding,
                  child: Column(
                    children: [
                      for (var i = 0; i < shares.length; i++)
                        ShareRow(
                          emoji: shares[i].place.emoji,
                          name: shares[i].place.name,
                          kind: shares[i].place.groupId == null
                              ? 'Pocket'
                              : occasionGroupName(groups, shares[i].place),
                          amount: fmt.format(shares[i].total),
                          share: '${(total == 0 ? 0 : shares[i].total * 100 / total).toStringAsFixed(1)}%',
                          fraction: biggest == 0 ? 0 : shares[i].total / biggest,
                          color: context.colors.accent,
                          minHeight: 76,
                          divider: i < shares.length - 1,
                          // An occasion's row opens the occasion.
                          onTap: shares[i].place.groupId == null
                              ? null
                              : () => unawaited(context.push(Routes.occasion(shares[i].place.id))),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            for (final g in groupByDay(expenses))
              DayCard(
                group: g,
                today: today,
                format: fmt,
                categories: categories,
                tagOf: tagOf,
                onRow: (e, rowContext, {required held}) => unawaited(
                  onExpenseRow(context, ref, e, rowContext, held: held, tag: tagOf(e), ring: false),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// The accent card at the top: round arrows to the months on either side,
/// and between them the month, its total and how many expenses that is. The
/// middle opens the month pop-up.
class _MonthCard extends StatelessWidget {
  const _MonthCard({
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
          _Arrow(icon: Symbols.chevron_left_rounded, label: 'Previous month', onTap: onPrevious),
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
                      FitTitle(
                        total,
                        style: boardText(36, 44, FontWeight.w800, letterSpacing: -0.8, color: c.onFill),
                      ),
                      const SizedBox(height: 2),
                      FitTitle(
                        note,
                        style: boardText(13.5, 20, FontWeight.w600, tabular: true, color: c.onFillDim),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _Arrow(icon: Symbols.chevron_right_rounded, label: 'Next month', onTap: onNext),
        ],
      ),
    );
  }
}

/// A round month arrow on the accent card (Calendar's own).
class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.label, required this.onTap});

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
      child: SizedBox(
        width: 40,
        height: 40,
        child: Icon(icon, size: 24, color: c.accentFill),
      ),
    );
  }
}
