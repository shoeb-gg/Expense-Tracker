/// The pieces of bill reminders that more than one screen shows: a bill's
/// row, the "Bills to pay" card of Home, and what a tap on a bill offers.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

/// Opens Add expense filled in from [reminder]; saving there marks it paid.
void payReminder(BuildContext context, Reminder reminder) {
  unawaited(context.push(Routes.add(reminder: reminder.id)));
}

/// Skips [reminder] this time (it comes back the next time), with Undo.
Future<void> skipReminder(BuildContext context, WidgetRef ref, Reminder reminder) async {
  final actions = ref.read(reminderActionsProvider);
  final repo = ref.read(remindersRepoProvider);
  final today = ref.read(todayProvider);
  // Skipping the last bill due removes its row (and this context) while
  // the skip finishes; the toast goes on the overlay, which stays.
  final overlay = toastOverlay(context);
  final before = await actions.markDone(reminder.id);
  if (before == null) return;
  final next = (await repo.get(reminder.id))?.nextDue;
  showToastOn(
    overlay,
    '${reminder.name} skipped',
    detail: next == null ? null : 'Next reminder: ${nextLabel(next, today)}',
    onUndo: () => unawaited(actions.undoDone(before)),
  );
}

/// What a tap on a bill that is due offers: Paid, Skip this time, Edit.
Future<void> showDueReminderSheet(BuildContext context, WidgetRef ref, Reminder reminder) async {
  final fmt = ref.read(amountFormatProvider);
  final today = ref.read(todayProvider);
  final usual = reminder.amount == null ? '' : ' Usually ${fmt.format(reminder.amount!)}.';
  final choice = await showAppSheet<_DueChoice>(
    context,
    builder: (sheet) => AppSheet(
      title: reminder.name,
      message: '${dueLabel(reminder, today)}.$usual',
      children: [
        SheetActionRow(
          icon: Symbols.check_rounded,
          label: 'Paid, add the expense',
          onTap: () => Navigator.of(sheet).pop(_DueChoice.paid),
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
  switch (choice) {
    case _DueChoice.paid:
      payReminder(context, reminder);
    case _DueChoice.skip:
      await skipReminder(context, ref, reminder);
    case _DueChoice.edit:
      unawaited(context.push(Routes.editReminder(reminder.id)));
  }
}

enum _DueChoice { paid, skip, edit }

/// A bill that is due: its category tile, its name, "Due today" or how late
/// with the usual amount, and the Paid pill. A tap on the row offers Paid,
/// Skip this time and Edit.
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
        onTap: () => payReminder(context, reminder),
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
