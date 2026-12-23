/// The pieces of bill reminders that more than one screen shows: a bill's
/// row, the "Bills to pay" card of Home, and what a tap on a bill offers.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/days.dart';
import '../../core/format.dart';
import '../../core/text_wrap.dart';
import '../../data/db.dart';
import '../../router.dart';
import '../../state/providers.dart';
import '../../state/reminders.dart';
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import 'reminder_logic.dart';

/// The quiet second line of a bill's row: an optional first part in a colour
/// ([alert] in the warning colour for "3 days late", [strong] in the accent
/// for "Due today"), then [text].
class ReminderSub extends StatelessWidget {
  const ReminderSub(this.text, {super.key, this.alert, this.strong});

  final String text;
  final String? alert;
  final String? strong;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lead = alert ?? strong;
    return Text.rich(
      TextSpan(
        children: [
          if (lead != null)
            TextSpan(
              text: lead,
              style: TextStyle(color: alert != null ? c.bad : c.accent, fontWeight: FontWeight.w700),
            ),
          if (lead != null && text.isNotEmpty) const TextSpan(text: ' · '),
          TextSpan(text: text),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppText.tabular(AppText.sub).copyWith(color: c.text3),
    );
  }
}

/// The green tick at the left of the "paid" toast (toasts are dark in both
/// themes, so it takes the dark theme's green).
class ToastCheck extends StatelessWidget {
  const ToastCheck({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = c.brightness == Brightness.light ? c.copyWith(brightness: Brightness.dark) : c;
    return Icon(Symbols.check_circle_rounded, size: 24, color: dark.budgetOk);
  }
}

/// What the user said about a bill: add its payment as an expense, the
/// payment is in the app already, skip it this time, or edit the reminder.
enum _DueChoice { add, alreadyAdded, skip, edit }

/// "Paid" on [reminder]: asks whether to add the expense or whether it is in
/// the app already, so a payment entered by hand is not entered twice.
Future<void> payReminder(BuildContext context, WidgetRef ref, Reminder reminder) async {
  final entered = await _enteredPayment(ref, reminder);
  if (!context.mounted) return;
  final choice = await showAppSheet<_DueChoice>(
    context,
    builder: (sheet) => AppSheet(
      title: reminder.name,
      message: keepLastWordsTogether('Is the payment already in your expenses?'),
      children: [
        SheetActionRow(
          icon: Symbols.add_rounded,
          label: 'Add the expense',
          onTap: () => Navigator.of(sheet).pop(_DueChoice.add),
        ),
        SheetActionRow(
          icon: Symbols.check_rounded,
          label: 'Already added',
          detail: entered,
          onTap: () => Navigator.of(sheet).pop(_DueChoice.alreadyAdded),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  await _act(context, ref, reminder, choice);
}

/// What a tap on a bill that is due offers: Paid (with or without adding the
/// expense), Skip this time, Edit.
Future<void> showDueReminderSheet(BuildContext context, WidgetRef ref, Reminder reminder) async {
  final fmt = ref.read(amountFormatProvider);
  final today = ref.read(todayProvider);
  final usual = reminder.amount == null ? '' : ' Usually ${fmt.format(reminder.amount!)}.';
  final entered = await _enteredPayment(ref, reminder);
  if (!context.mounted) return;
  final choice = await showAppSheet<_DueChoice>(
    context,
    builder: (sheet) => AppSheet(
      title: reminder.name,
      message: '${dueLabel(reminder, today)}.$usual',
      children: [
        SheetActionRow(
          icon: Symbols.add_rounded,
          label: 'Paid, add the expense',
          onTap: () => Navigator.of(sheet).pop(_DueChoice.add),
        ),
        SheetActionRow(
          icon: Symbols.check_rounded,
          label: 'Paid, already added',
          detail: entered,
          onTap: () => Navigator.of(sheet).pop(_DueChoice.alreadyAdded),
        ),
        SheetActionRow(
          icon: Symbols.skip_next_rounded,
          label: 'Skip this time',
          onTap: () => Navigator.of(sheet).pop(_DueChoice.skip),
        ),
        SheetActionRow(
          icon: Symbols.edit_rounded,
          label: 'Edit reminder',
          onTap: () => Navigator.of(sheet).pop(_DueChoice.edit),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  await _act(context, ref, reminder, choice);
}

/// The expense that looks like the payment of [reminder], in words ("2,340
/// on Oct 15"), or null when none is found.
Future<String?> _enteredPayment(WidgetRef ref, Reminder reminder) async {
  final fmt = ref.read(amountFormatProvider);
  final today = ref.read(todayProvider);
  final expenses = ref.read(expensesRepoProvider);
  final category = await ref.read(categoriesRepoProvider).get(reminder.categoryId);
  final spent = await expenses.listRange(
    reminder.pocketId,
    paymentsSince(reminder),
    today,
    categoryId: reminder.categoryId,
  );
  final payment = paymentAmong(spent, reminder, category?.name ?? '');
  if (payment == null) return null;
  final day = payment.day;
  return '${fmt.format(payment.amount)} on ${sameYear(day, today) ? monthDay(day) : mediumDate(day)}';
}

Future<void> _act(BuildContext context, WidgetRef ref, Reminder reminder, _DueChoice choice) async {
  switch (choice) {
    case _DueChoice.add:
      // Add expense filled in from the bill; saving there marks it paid.
      unawaited(context.push(Routes.add(reminder: reminder.id)));
    case _DueChoice.alreadyAdded:
      await _moveOn(context, ref, reminder, '${reminder.name} paid', leading: const ToastCheck());
    case _DueChoice.skip:
      await _moveOn(context, ref, reminder, '${reminder.name} skipped');
    case _DueChoice.edit:
      unawaited(context.push(Routes.editReminder(reminder.id)));
  }
}

/// Moves [reminder] on to its next time without adding an expense, and says
/// so with [message] and Undo.
Future<void> _moveOn(
  BuildContext context,
  WidgetRef ref,
  Reminder reminder,
  String message, {
  Widget? leading,
}) async {
  final actions = ref.read(reminderActionsProvider);
  final repo = ref.read(remindersRepoProvider);
  final today = ref.read(todayProvider);
  // The last bill due takes its row (and this context) with it while this
  // finishes; the toast goes on the overlay, which stays.
  final overlay = toastOverlay(context);
  final before = await actions.markDone(reminder.id);
  if (before == null) return;
  final next = (await repo.get(reminder.id))?.nextDue;
  showToastOn(
    overlay,
    message,
    detail: next == null ? null : 'Next reminder: ${nextLabel(next, today)}',
    leading: leading,
    onUndo: () => unawaited(actions.undoDone(before)),
  );
}

/// A bill that is due: its category tile, its name, "Due today" or how late
/// with the usual amount, and the Paid pill (see [payReminder]). A tap on the
/// row offers Paid, Skip this time and Edit.
class DueReminderRow extends ConsumerWidget {
  const DueReminderRow({super.key, required this.reminder, required this.divider});

  final Reminder reminder;
  final bool divider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final today = ref.watch(todayProvider);
    final fmt = ref.watch(amountFormatProvider);
    final category = ref.watch(categoriesByIdProvider)[reminder.categoryId];
    final late = today > reminder.nextDue;
    final label = dueLabel(reminder, today);
    final usual = reminder.amount == null ? '' : fmt.format(reminder.amount!);
    return ListRow(
      leading: EmojiTile(emoji: category?.emoji ?? ''),
      title: reminder.name,
      subtitleWidget: ReminderSub(usual, alert: late ? label : null, strong: late ? null : label),
      trailing: Pill(
        label: 'Paid',
        tone: PillTone.accent,
        leading: Icon(Symbols.check_rounded, size: 18, color: c.onFill),
        semanticLabel: 'Mark ${reminder.name} as paid',
        onTap: () => unawaited(payReminder(context, ref, reminder)),
      ),
      divider: divider,
      semanticLabel: '${reminder.name}, $label',
      onTap: () => unawaited(showDueReminderSheet(context, ref, reminder)),
    );
  }
}

/// "Bills to pay": the card at the top of Home while a bill of the pocket in
/// view is due. Nothing at all when none is.
class BillsToPayCard extends ConsumerWidget {
  const BillsToPayCard({super.key, required this.pocketId});

  final int pocketId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = [
      for (final r in ref.watch(dueRemindersProvider))
        if (r.pocketId == pocketId) r,
    ];
    if (due.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: BandCard(
        title: 'Bills to pay',
        icon: Symbols.notifications_active_rounded,
        trailingText: '${due.length} due',
        child: Padding(
          padding: BandCard.listPadding,
          child: Column(
            children: [
              for (var i = 0; i < due.length; i++) DueReminderRow(reminder: due[i], divider: i < due.length - 1),
            ],
          ),
        ),
      ),
    );
  }
}
