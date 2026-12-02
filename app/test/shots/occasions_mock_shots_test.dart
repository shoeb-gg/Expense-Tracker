/// Design-review pictures of Occasions (not built yet): one-time spending
/// like a trip or a wedding gift, kept out of the monthly total. See
/// `test/support/mock_kit.dart` for how to write them.
@Tags(['shots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart' as ms;
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/features/add/add_styles.dart';
import 'package:spill_the_bills/features/add/pocket_parts.dart';
import 'package:spill_the_bills/features/charts/chart_parts.dart';
import 'package:spill_the_bills/features/home/home_list.dart';
import 'package:spill_the_bills/features/home/home_state.dart';
import 'package:spill_the_bills/features/home/pocket_button.dart';
import 'package:spill_the_bills/features/home/pocket_switch.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/providers.dart';
import 'package:spill_the_bills/theme/symbols.dart';
import 'package:spill_the_bills/theme/text.dart';
import 'package:spill_the_bills/theme/tokens.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../support/board.dart';
import '../support/mock_kit.dart';
import '../support/shots.dart';

/// An occasion as the mock shows it.
class _Occasion {
  const _Occasion({
    required this.emoji,
    required this.name,
    required this.group,
    required this.when,
    required this.count,
    required this.total,
    this.open = true,
  });

  final String emoji;
  final String name;

  /// "Tour", "Gifts".
  final String group;

  /// "Oct 16 to 18", "Mar 2026".
  final String when;
  final int count;
  final String total;
  final bool open;

  String get expenses => count == 1 ? '1 expense' : '$count expenses';
}

const _cox = _Occasion(
  emoji: '\u{1F3D6}\u{FE0F}',
  name: "Cox's Bazar",
  group: 'Tour',
  when: 'Oct 16 to 18',
  count: 5,
  total: '12,400',
);
const _wedding = _Occasion(
  emoji: '\u{1F48D}',
  name: "Niece's wedding",
  group: 'Gifts',
  when: 'Since Oct 10',
  count: 2,
  total: '5,000',
);
const _sajek = _Occasion(
  emoji: '\u{26F0}\u{FE0F}',
  name: 'Sajek Valley',
  group: 'Tour',
  when: 'Mar 2026',
  count: 9,
  total: '8,650',
  open: false,
);
const _birthday = _Occasion(
  emoji: '\u{1F382}',
  name: "Colleague's birthday",
  group: 'Gifts',
  when: 'Aug 2026',
  count: 1,
  total: '1,500',
  open: false,
);

const int _today = 20744; // 18 Oct 2026, the pinned test day

/// What was spent in Cox's Bazar: (days before today, category, title, amount).
const _coxSpending = [
  (0, 'Snacks', 'Seafood dinner', 1850),
  (0, 'Shopping', 'Shell crafts', 950),
  (1, 'Gifts', 'Dried fish for family', 1200),
  (2, 'Transportation', 'Bus tickets', 3000),
  (2, 'Miscellaneous', 'Hotel, 2 nights', 5400),
];

/// A pill with a plus: "Add".
class _AddPill extends StatelessWidget {
  const _AddPill();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pill(
      label: 'Add',
      tone: PillTone.accent,
      leading: Icon(Symbols.add_rounded, size: 18, color: c.onFill),
      onTap: () {},
    );
  }
}

/// "Occasions": the card at the top of Home while an occasion is open.
class _OccasionsCard extends StatelessWidget {
  const _OccasionsCard(this.open);

  final List<_Occasion> open;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: BandCard(
        title: 'Occasions',
        icon: ms.Symbols.local_activity_rounded,
        trailingText: '${open.length} open',
        child: Padding(
          padding: BandCard.listPadding,
          child: Column(
            children: [
              for (var i = 0; i < open.length; i++)
                MockRow(
                  leading: EmojiTile(emoji: open[i].emoji),
                  title: open[i].name,
                  subtitle: MockSub('${open[i].group} · ${open[i].total} so far'),
                  trailing: const _AddPill(),
                  divider: i < open.length - 1,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of a pop-up panel or a sheet: the tile colour, an emoji box, a name
/// over a quiet line, and what [trailing] holds.
class _PanelRow extends StatelessWidget {
  const _PanelRow({
    required this.emoji,
    required this.name,
    required this.note,
    required this.trailing,
    this.selected = false,
  });

  final String emoji;
  final String name;
  final String note;
  final Widget trailing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 64,
      padding: const EdgeInsets.only(left: 10, right: 16),
      decoration: BoxDecoration(
        color: selected ? c.accentSoft : c.tile,
        borderRadius: BorderRadius.circular(16),
        border: selected ? Border.all(color: c.accent, width: 2) : null,
      ),
      child: Row(
        children: [
          EmojiTile(emoji: emoji, background: c.surface),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.rowTitle.copyWith(
                          color: c.text,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                    if (selected) ...[const SizedBox(width: 8), InUseBadge(background: c.surface)],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.tabular(AppText.sub).copyWith(color: c.text3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? c.accent : Colors.transparent,
        shape: BoxShape.circle,
        border: selected ? null : Border.all(color: c.popStub, width: 2),
      ),
      child: selected ? Icon(Symbols.check_rounded, size: 18, color: c.onAccent) : null,
    );
  }
}

/// A quiet button of the pocket panel ("Add pocket", "Manage").
class _PanelButton extends StatelessWidget {
  const _PanelButton(this.label, {this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 48,
      decoration: BoxDecoration(color: c.tile, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 20, color: c.accent), const SizedBox(width: 6)],
          Text(label, style: AppText.buttonQuiet.copyWith(color: c.text)),
        ],
      ),
    );
  }
}

/// The small label over a group of rows in a panel or sheet.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 8),
    child: Text(text, style: AppText.overline.copyWith(color: context.colors.text3)),
  );
}

/// Home's pocket button, opened: the pockets as today, then the open
/// occasions and a way to all of them. Drawn like the app's own panel.
class _SwitchPanel extends ConsumerWidget {
  const _SwitchPanel({required this.buttonRect, this.open = const [_cox, _wedding]});

  final Rect buttonRect;

  /// The occasions that are open now.
  final List<_Occasion> open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final pocket = ref.watch(currentPocketProvider)!;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: c.scrimPocket)),
          Positioned.fromRect(
            rect: buttonRect,
            child: PocketButton(pocket: pocket, open: true, onTap: () {}),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: buttonRect.bottom + 8,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.pop,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [popupShadow(c)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Your pockets', style: AppText.screenTitle.copyWith(color: c.text)),
                  const SizedBox(height: 2),
                  Text('Tap one to switch to it.', style: AppText.body.copyWith(color: c.text2)),
                  const SizedBox(height: 14),
                  _PanelRow(
                    emoji: pocket.emoji,
                    name: pocket.name,
                    note: '34,555 this month',
                    selected: true,
                    trailing: const _Radio(selected: true),
                  ),
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Expanded(child: _PanelButton('Add pocket', icon: Symbols.add_rounded)),
                      SizedBox(width: 12),
                      Expanded(child: _PanelButton('Manage')),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text('Occasions', style: AppText.screenTitle.copyWith(color: c.text)),
                  const SizedBox(height: 2),
                  Text(
                    open.isEmpty ? 'For a trip, a wedding gift and the like.' : 'Tap one to open it.',
                    style: AppText.body.copyWith(color: c.text2),
                  ),
                  const SizedBox(height: 14),
                  for (final o in open) ...[
                    _PanelRow(
                      emoji: o.emoji,
                      name: o.name,
                      note: '${o.group} · ${o.total} so far',
                      trailing: const RowChevron(),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const Row(
                    children: [
                      Expanded(child: _PanelButton('New occasion', icon: Symbols.add_rounded)),
                      SizedBox(width: 12),
                      Expanded(child: _PanelButton('All occasions')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One category of an occasion: its tile, name, amount, and a bar with its
/// share (the rows of Charts and of the category screen).
class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({
    required this.name,
    required this.amount,
    required this.total,
    required this.max,
    required this.divider,
  });

  final String name;
  final int amount;
  final int total;
  final int max;
  final bool divider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final cat = categoryNamed(ref, name);
    final fmt = ref.watch(amountFormatProvider);
    return SizedBox(
      height: 68,
      child: Row(
        children: [
          const SizedBox(width: 16),
          EmojiTile(emoji: cat.emoji),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 68,
              margin: const EdgeInsets.only(right: 16),
              decoration: divider ? BoxDecoration(border: Border(bottom: BorderSide(color: c.line))) : null,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.rowTitle),
                      ),
                      const SizedBox(width: 8),
                      Text(fmt.format(amount * 100), style: AppText.rowAmount),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 16,
                    child: Row(
                      children: [
                        Expanded(
                          child: ShareBar(fraction: amount / max, color: context.categoryColor(cat.color)),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 44),
                          child: Text(
                            '${(amount * 100 / total).toStringAsFixed(1)}%',
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            softWrap: false,
                            style: ChartText.share(c),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An occasion's own page: what it cost, by category, day by day, and Add.
class _OccasionPage extends ConsumerWidget {
  const _OccasionPage({this.finished = false, this.empty = false});

  final bool finished;

  /// Just made: nothing spent yet.
  final bool empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.watch(amountFormatProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final spending = empty ? const <(int, String, String, int)>[] : _coxSpending;
    final expenses = [
      for (var i = 0; i < spending.length; i++)
        Expense(
          id: 9000 + i,
          pocketId: 1,
          categoryId: categoryNamed(ref, _coxSpending[i].$2).id,
          amount: _coxSpending[i].$4 * 100,
          note: _coxSpending[i].$3,
          day: _today - _coxSpending[i].$1,
          createdAt: DateTime(2026, 10, 18, 12, 30 - i),
          updatedAt: DateTime(2026, 10, 18, 12, 30 - i),
        ),
    ];
    final byCategory = <String, int>{};
    for (final s in spending) {
      byCategory[s.$2] = (byCategory[s.$2] ?? 0) + s.$4;
    }
    final ranked = byCategory.entries.toList()..sort((a, b) => b.value - a.value);
    final total = ranked.fold<int>(0, (sum, e) => sum + e.value);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubHeader(
              title: _cox.name,
              subtitle: _cox.group,
              trailing: RoundIconButton(icon: Symbols.edit_rounded, onTap: () {}),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 2, bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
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
                            child: Text(_cox.emoji, style: emojiText(32)),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            finished ? 'Spent on this occasion' : 'Spent so far',
                            style: boardText(15, 20, FontWeight.w700, color: c.onFillDim),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            fmt.format(total * 100),
                            style: boardText(40, 48, FontWeight.w800, letterSpacing: -0.8, color: c.onFill),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            empty
                                ? 'Open · started today'
                                : '${finished ? 'Finished' : 'Open'} · ${_cox.when} · ${_cox.expenses}',
                            style: boardText(13.5, 20, FontWeight.w600, color: c.onFillDim),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (empty)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: MessageCard(
                        icon: Symbols.receipt_long_rounded,
                        title: 'Nothing here yet',
                        message: 'Tap Add expense for the first one.',
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: BandCard(
                        title: 'By category',
                        trailingText: '${ranked.length} categories',
                        child: Padding(
                          padding: BandCard.listPadding,
                          child: Column(
                            children: [
                              for (var i = 0; i < ranked.length; i++)
                                _CategoryRow(
                                  name: ranked[i].key,
                                  amount: ranked[i].value,
                                  total: total,
                                  max: ranked.first.value,
                                  divider: i < ranked.length - 1,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  for (final g in groupByDay(expenses))
                    DayCard(
                      group: g,
                      today: _today,
                      format: fmt,
                      categories: categories,
                      onRow: (_, _, {required held}) {},
                    ),
                ],
              ),
            ),
            // Docked like Edit and Delete on an expense: adding to it, and
            // finishing it, are always in view.
            DockedBar(
              padding: DockedBar.twoButtonPadding,
              child: finished
                  ? PrimaryButton(
                      label: 'Open again',
                      icon: ms.Symbols.restart_alt_rounded,
                      tone: ButtonTone.quiet,
                      onPressed: () {},
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: PrimaryButton(label: 'Add expense', icon: Symbols.add_rounded, onPressed: () {}),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PrimaryButton(
                            label: 'Finish',
                            icon: ms.Symbols.flag_rounded,
                            tone: ButtonTone.quiet,
                            onPressed: () {},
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

/// All occasions, group by group, and New occasion.
class _OccasionList extends StatelessWidget {
  const _OccasionList();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget group(String name, String total, List<_Occasion> items) => BandCard(
      title: name,
      trailingText: '$total in all',
      child: Padding(
        padding: BandCard.listPadding,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++)
              MockRow(
                leading: EmojiTile(emoji: items[i].emoji),
                title: items[i].name,
                subtitle: MockSub(
                  items[i].open ? items[i].when : '${items[i].when} · ${items[i].expenses}',
                  strong: items[i].open ? 'Open' : null,
                ),
                trailing: Text(items[i].total, style: AppText.rowAmount.copyWith(color: c.text)),
                divider: i < items.length - 1,
              ),
          ],
        ),
      ),
    );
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
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(16, 2, 16, FadeDock.listRoom(context)),
                      children: [
                        group('Tour', '21,050', const [_cox, _sajek]),
                        const SizedBox(height: 12),
                        group('Gifts', '6,500', const [_wedding, _birthday]),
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
                        onPressed: () {},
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

/// A choice chip of the form's Group card.
class _GroupChip extends StatelessWidget {
  const _GroupChip(this.label, {this.selected = false, this.add = false});

  final String label;
  final bool selected;
  final bool add;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: selected ? c.accentSoft : c.tile,
        borderRadius: BorderRadius.circular(20),
        border: selected ? Border.all(color: c.accent, width: 2) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected) ...[Icon(Symbols.check_rounded, size: 18, color: c.accent), const SizedBox(width: 6)],
          if (add) ...[Icon(Symbols.add_rounded, size: 18, color: c.accent), const SizedBox(width: 6)],
          Text(
            label,
            style: AppText.pill.copyWith(color: c.text, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// New occasion: its name and emoji, and the group it belongs to.
class _OccasionForm extends StatelessWidget {
  const _OccasionForm();

  static const _trips = ['\u{2708}\u{FE0F}', '\u{1F3D6}\u{FE0F}', '\u{26F0}\u{FE0F}', '\u{1F3D5}\u{FE0F}', '\u{1F686}', '\u{1F9F3}'];
  static const _events = ['\u{1F48D}', '\u{1F382}', '\u{1F381}', '\u{1F389}', '\u{1F54C}', '\u{1F393}'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget emojis(String title, List<String> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: AppText.overline.copyWith(color: c.text3)),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final e in list)
              EmojiTile(
                emoji: e,
                background: e == _cox.emoji ? c.accentSoft : null,
                border: e == _cox.emoji ? Border.all(color: c.accent, width: 2) : null,
              ),
          ],
        ),
      ],
    );
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubHeader.form(title: 'New occasion', onCancel: () {}, onSave: () {}),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: liftShadows(c),
                    ),
                    foregroundDecoration: edgeDecoration(c, BorderRadius.circular(20)),
                    child: Row(
                      children: [
                        EmojiTile(emoji: _cox.emoji, size: 56, radius: 18, emojiSize: 28),
                        const SizedBox(width: 12),
                        Expanded(child: MockField(text: _cox.name)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  BandCard(
                    title: 'Group',
                    bodyPadding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _GroupChip('Tour', selected: true),
                            _GroupChip('Gifts'),
                            _GroupChip('New group', add: true),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'A group keeps occasions of one kind together, like all your tours.',
                          style: AppText.body.copyWith(color: c.text2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  BandCard(
                    title: 'Emoji',
                    bodyPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        emojis('Trips', _trips),
                        const SizedBox(height: 12),
                        emojis('Events', _events),
                        const SizedBox(height: 16),
                        Container(
                          height: 44,
                          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Symbols.keyboard_rounded, size: 20, color: c.text2),
                              const SizedBox(width: 8),
                              Text('Pick any emoji from your keyboard', style: AppText.buttonQuiet.copyWith(color: c.text)),
                            ],
                          ),
                        ),
                      ],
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

Pocket _asPocket(_Occasion o, int id) => Pocket(
  id: id,
  name: o.name,
  emoji: o.emoji,
  sortOrder: id,
  isDefault: false,
  createdAt: DateTime(2026, 10, 16),
);

void main() {
  setUpAll(() async {
    await loadShotFonts();
    await loadMockIcons();
  });

  Future<AppDatabase> open(
    WidgetTester tester, {
    String location = Routes.home,
    AppSettings settings = const AppSettings(),
    double height = 780,
  }) async {
    final db = await sampleDatabase(tester);
    await pumpApp(tester, db: db, location: location, settings: settings);
    await boardHeight(tester, height);
    return db;
  }

  testWidgets('occasions: start one from the pocket button', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const MockHome());
    final rect = tester.getRect(find.byType(PocketButton));
    await pushMock(tester, _SwitchPanel(buttonRect: rect, open: const []), opaque: false);
    await saveBoard(tester, 'occasion_start');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: the new occasion, nothing spent yet', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const _OccasionPage(empty: true));
    await saveBoard(tester, 'occasion_new_page');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: Home while occasions are open', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const MockHome(top: [_OccasionsCard([_cox, _wedding])]));
    await saveBoard(tester, 'occasion_home');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: the pocket button lists them', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const MockHome(top: [_OccasionsCard([_cox, _wedding])]));
    final rect = tester.getRect(find.byType(PocketButton));
    await pushMock(tester, _SwitchPanel(buttonRect: rect), opaque: false);
    await saveBoard(tester, 'occasion_switch');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: the page of one occasion', (tester) async {
    final db = await open(tester, height: 1370);
    await pushMock(tester, const _OccasionPage());
    await saveBoard(tester, 'occasion_page');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: Finish asks first', (tester) async {
    final db = await open(tester, height: 1370);
    await pushMock(tester, const _OccasionPage());
    final context = tester.element(find.byType(_OccasionPage));
    showAppDialog(
      context,
      title: "Finish Cox's Bazar?",
      boldLine: 'It leaves Home and Add expense.',
      quietLine: 'Its expenses stay. You can open it again any time.',
      cancelLabel: 'Not yet',
      actionLabel: 'Finish',
    ).ignore();
    await saveBoard(tester, 'occasion_finish_ask');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: a finished occasion', (tester) async {
    final db = await open(tester, height: 1370);
    await pushMock(tester, const _OccasionPage(finished: true));
    await saveBoard(tester, 'occasion_finished');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: Add expense, going into the occasion', (tester) async {
    final db = await sampleDatabase(tester);
    final id = await tester.runAsync(() => PocketsRepo(db).add(name: _cox.name, emoji: _cox.emoji));
    await pumpApp(tester, db: db, location: Routes.add(), settings: AppSettings(currentPocketId: id));
    await tester.tap(find.text('Snacks').first);
    await settle(tester);
    for (final k in '1850'.split('')) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    await saveBoard(tester, 'occasion_add');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: Add expense, choosing where it goes', (tester) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => PocketsRepo(db).add(name: _cox.name, emoji: _cox.emoji));
    await pumpApp(tester, db: db, location: Routes.add());
    final context = tester.element(find.byType(Scaffold).last);
    final personal = await tester.runAsync(() => PocketsRepo(db).defaultPocket());
    showAppSheet<void>(
      context,
      builder: (_) => AppSheet(
        title: 'Save in',
        message: 'Tap where this expense should go.',
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const _SectionLabel('Pockets'),
              PocketOptionRow(pocket: personal!, selected: true, note: 'It will be saved here', onTap: () {}),
              const SizedBox(height: 16),
              const _SectionLabel('Open occasions'),
              PocketOptionRow(pocket: _asPocket(_cox, 91), selected: false, note: '', onTap: () {}),
              const SizedBox(height: 8),
              PocketOptionRow(pocket: _asPocket(_wedding, 92), selected: false, note: '', onTap: () {}),
            ],
          ),
        ],
      ),
    ).ignore();
    await saveBoard(tester, 'occasion_pick');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: all of them', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const _OccasionList());
    await saveBoard(tester, 'occasion_list');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: new occasion', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const _OccasionForm());
    await saveBoard(tester, 'occasion_form');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('occasions: Home with bills and occasions, light Coral', (tester) async {
    final db = await open(
      tester,
      settings: const AppSettings(mood: Mood.coral, themeMode: AppThemeMode.light),
    );
    await pushMock(tester, const MockHome(top: [_OccasionsCard([_cox, _wedding])]));
    await saveBoard(tester, 'occasion_home_light');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);
}
