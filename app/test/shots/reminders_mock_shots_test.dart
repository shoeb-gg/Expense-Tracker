/// Design-review pictures of the bill reminders flow (not built yet). See
/// `test/support/mock_kit.dart` for how to write them.
@Tags(['shots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart' as ms;
import 'package:spill_the_bills/data/categories_repo.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/providers.dart';
import 'package:spill_the_bills/theme/symbols.dart';
import 'package:spill_the_bills/theme/text.dart';
import 'package:spill_the_bills/theme/tokens.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../support/board.dart';
import '../support/mock_kit.dart';
import '../support/shots.dart';

/// A reminder as the mock shows it.
class _Bill {
  const _Bill({
    required this.category,
    required this.schedule,
    required this.usual,
    this.next = '',
    this.late,
    this.dueToday = false,
  });

  /// Name of its category (and of the reminder).
  final String category;

  /// "Every month on the 18th".
  final String schedule;

  /// The usual amount, as shown.
  final String usual;

  /// When it is next due, for the ones not due yet ("Nov 1").
  final String next;

  /// "3 days late", or null.
  final String? late;
  final bool dueToday;
}

const _electric = _Bill(
  category: 'Electric Bill',
  schedule: 'Every month on the 18th',
  usual: '6,765',
  dueToday: true,
);
const _internet = _Bill(
  category: 'Internet Bill',
  schedule: 'Every month on the 15th',
  usual: '1,200',
  late: '3 days late',
);
const _upcoming = [
  _Bill(category: 'Groceries', schedule: 'Every Friday', usual: '2,500', next: 'Fri'),
  _Bill(category: 'Phone', schedule: 'Every month on the 25th', usual: '500', next: 'Oct 25'),
  _Bill(category: 'House Rent', schedule: 'Every month on the 1st', usual: '22,800', next: 'Nov 1'),
  _Bill(category: 'Gym', schedule: 'Every month on the 5th', usual: '1,500', next: 'Nov 5'),
];

/// The "Paid" pill of a bill that is due.
class _PaidPill extends StatelessWidget {
  const _PaidPill();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pill(
      label: 'Paid',
      tone: PillTone.accent,
      leading: Icon(Symbols.check_rounded, size: 18, color: c.onFill),
      onTap: () {},
    );
  }
}

/// A bill that is due: its category tile, name, "Due today" or how late,
/// the usual amount, and the Paid pill.
class _DueRow extends ConsumerWidget {
  const _DueRow(this.bill, {required this.divider});

  final _Bill bill;
  final bool divider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MockRow(
      leading: EmojiTile(emoji: categoryNamed(ref, bill.category).emoji),
      title: bill.category,
      subtitle: MockSub(
        bill.usual,
        alert: bill.late,
        strong: bill.dueToday ? 'Due today' : null,
      ),
      trailing: const _PaidPill(),
      divider: divider,
    );
  }
}

/// "Bills to pay": the card at the top of Home while something is due.
class _BillsCard extends StatelessWidget {
  const _BillsCard(this.bills);

  final List<_Bill> bills;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: BandCard(
        title: 'Bills to pay',
        icon: ms.Symbols.notifications_active_rounded,
        trailingText: '${bills.length} due',
        child: Padding(
          padding: BandCard.listPadding,
          child: Column(
            children: [
              for (var i = 0; i < bills.length; i++) _DueRow(bills[i], divider: i < bills.length - 1),
            ],
          ),
        ),
      ),
    );
  }
}

/// Settings > Bill reminders: what is due, what is coming, and Add.
class _ReminderList extends ConsumerWidget {
  const _ReminderList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    const due = [_electric, _internet];
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubHeader(title: 'Bill reminders'),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(16, 2, 16, FadeDock.listRoom(context)),
                      children: [
                        BandCard(
                          title: 'Due now',
                          icon: ms.Symbols.notifications_active_rounded,
                          trailingText: '${due.length} to pay',
                          child: Padding(
                            padding: BandCard.listPadding,
                            child: Column(
                              children: [
                                for (var i = 0; i < due.length; i++)
                                  _DueRow(due[i], divider: i < due.length - 1),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        BandCard(
                          title: 'Coming up',
                          trailingText: 'Tap one to change it',
                          child: Padding(
                            padding: BandCard.listPadding,
                            child: Column(
                              children: [
                                for (var i = 0; i < _upcoming.length; i++)
                                  MockRow(
                                    leading: EmojiTile(emoji: categoryNamed(ref, _upcoming[i].category).emoji),
                                    title: _upcoming[i].category,
                                    subtitle: MockSub(_upcoming[i].schedule),
                                    trailing: RowValue(_upcoming[i].next),
                                    divider: i < _upcoming.length - 1,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        BandCard(
                          title: 'How reminders work',
                          bodyPadding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: Text(
                            'On the day a bill is due you get a notification. '
                            'It comes back every day until you mark the bill '
                            'paid, which adds the expense for you.',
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
                        label: 'Add reminder',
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

enum _Repeat { daily, weekly, monthly }

/// Add reminder: the name, its category, the usual amount, and when.
class _ReminderForm extends ConsumerWidget {
  const _ReminderForm({this.repeat = _Repeat.monthly});

  final _Repeat repeat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final emoji = categoryNamed(ref, 'Electric Bill').emoji;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubHeader.form(title: 'Add reminder', onCancel: () {}, onSave: () {}),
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
                        EmojiTile(emoji: emoji, size: 56, radius: 18, emojiSize: 28),
                        const SizedBox(width: 12),
                        const Expanded(child: MockField(text: 'Electric Bill')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  BandCard(
                    title: 'Category',
                    child: Padding(
                      padding: BandCard.listPadding,
                      child: MockRow(
                        leading: EmojiTile(emoji: emoji),
                        title: 'Electric Bill',
                        subtitle: const MockSub('Paying it adds an expense here'),
                        trailing: const RowChevron(),
                        divider: false,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  BandCard(
                    title: 'Usual amount',
                    trailingText: 'Optional',
                    bodyPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const MockField(text: '6,765'),
                        const SizedBox(height: 10),
                        Text(
                          'Filled in when you mark it paid. You can change it then.',
                          style: AppText.body.copyWith(color: c.text2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  BandCard(
                    title: 'Repeats',
                    bandHeight: BandCard.tallBand,
                    trailing: AppSegmented<_Repeat>(
                      segments: const [
                        Segment(_Repeat.daily, 'Daily'),
                        Segment(_Repeat.weekly, 'Weekly'),
                        Segment(_Repeat.monthly, 'Monthly'),
                      ],
                      value: repeat,
                      onChanged: (_) {},
                      size: SegmentedSize.compact,
                      segmentWidth: 70,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (repeat == _Repeat.monthly)
                          const ListRow(title: 'Day of the month', trailing: RowValue('18th'), height: 56),
                        if (repeat == _Repeat.weekly)
                          const ListRow(title: 'Day of the week', trailing: RowValue('Friday'), height: 56),
                        const ListRow(title: 'Time', trailing: RowValue('9:00 AM'), height: 56),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Text(
                            'Once it is due, it reminds you every day until you mark it paid.',
                            style: AppText.body.copyWith(color: c.text2),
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

/// A phone notification, drawn roughly: the phone styles the real one.
class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.body, required this.time});

  final String title;
  final String body;
  final String time;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const quiet = Color(0xFFB9BDC4);
    TextStyle text(double size, FontWeight weight, Color color) =>
        TextStyle(fontFamily: kFontFamily, fontSize: size, height: 1.4, fontWeight: weight, color: color);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: const Color(0xFF22252A), borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.accentFill, shape: BoxShape.circle),
                child: Icon(Symbols.receipt_long_rounded, size: 13, color: c.onFill),
              ),
              const SizedBox(width: 8),
              Text('Spill the Bills', style: text(12.5, FontWeight.w600, quiet)),
              Text('  ·  $time', style: text(12.5, FontWeight.w500, quiet)),
            ],
          ),
          const SizedBox(height: 10),
          Text(title, style: text(15, FontWeight.w700, const Color(0xFFF3F4F6))),
          const SizedBox(height: 2),
          Text(body, style: text(13.5, FontWeight.w500, quiet)),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Paid', style: text(14, FontWeight.w700, c.accent)),
              const SizedBox(width: 28),
              Text('Skip this time', style: text(14, FontWeight.w700, c.accent)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Notifications extends StatelessWidget {
  const _Notifications();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0B0C0E),
      body: Padding(
        padding: EdgeInsets.fromLTRB(12, 20, 12, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Notice(
              title: 'Electric Bill is due today',
              body: 'Usually 6,765. Tap Paid to add the expense.',
              time: 'now',
            ),
            SizedBox(height: 10),
            _Notice(
              title: 'Internet Bill is 3 days late',
              body: 'Usually 1,200. Reminding you every day until it is paid.',
              time: '9:00 AM',
            ),
          ],
        ),
      ),
    );
  }
}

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

  testWidgets('reminders: Home with bills to pay', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const MockHome(top: [_BillsCard([_electric, _internet])]));
    await saveBoard(tester, 'reminder_home');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: Home with bills to pay, light Iris', (tester) async {
    final db = await open(
      tester,
      settings: const AppSettings(mood: Mood.iris, themeMode: AppThemeMode.light),
    );
    await pushMock(tester, const MockHome(top: [_BillsCard([_electric, _internet])]));
    await saveBoard(tester, 'reminder_home_light');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: tap a bill (not the pill)', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const MockHome(top: [_BillsCard([_electric, _internet])]));
    final context = tester.element(find.byType(MockHome));
    showAppSheet<void>(
      context,
      builder: (_) => AppSheet(
        title: 'Electric Bill',
        message: 'Due today. Usually 6,765.',
        children: [
          SheetActionRow(icon: Symbols.check_rounded, label: 'Paid, add the expense', onTap: () {}),
          SheetActionRow(icon: ms.Symbols.skip_next_rounded, label: 'Skip this time', onTap: () {}),
          SheetActionRow(icon: Symbols.edit_rounded, label: 'Edit reminder', onTap: () {}),
        ],
      ),
    ).ignore();
    await saveBoard(tester, 'reminder_tap');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: the phone notification', (tester) async {
    final db = await open(tester, height: 352);
    await pushMock(tester, const _Notifications());
    await saveBoard(tester, 'reminder_notification');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: Paid opens Add expense filled in', (tester) async {
    final db = await open(tester, location: Routes.add());
    await tester.tap(find.text('Electric Bill').first);
    await settle(tester);
    for (final k in '6765'.split('')) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    await saveBoard(tester, 'reminder_pay');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: after Save', (tester) async {
    final db = await open(tester);
    await tester.runAsync(() async {
      final pocket = (await PocketsRepo(db).defaultPocket()).id;
      final cat = (await CategoriesRepo(db).all()).firstWhere((c) => c.name == 'Electric Bill').id;
      await ExpensesRepo(db).add(pocketId: pocket, categoryId: cat, amount: 676500, day: 20744);
    });
    await pushMock(tester, const MockHome(top: [_BillsCard([_internet])]));
    final context = tester.element(find.byType(MockHome));
    showToast(
      context,
      'Electric Bill paid',
      detail: 'Next reminder on Nov 18',
      leading: Icon(ms.Symbols.check_circle_rounded, size: 24, color: context.colors.budgetOk),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await saveBoard(tester, 'reminder_paid');
    await tester.pump(const Duration(seconds: 6));
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: the list', (tester) async {
    final db = await open(tester, height: 860);
    await pushMock(tester, const _ReminderList());
    await saveBoard(tester, 'reminder_list');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: add a reminder, monthly', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const _ReminderForm());
    await saveBoard(tester, 'reminder_form');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('reminders: add a reminder, weekly', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const _ReminderForm(repeat: _Repeat.weekly));
    await saveBoard(tester, 'reminder_form_weekly');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);
}
