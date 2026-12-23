import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import 'reminder_parts.dart';

/// The Reminders tab (`/reminders`): the bills that are due, the ones coming
/// up, and Add reminder. A due bill reminds every day until it is marked
/// paid (which can add the expense) or skipped.
class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final loaded = ref.watch(remindersProvider).hasValue;
    final due = ref.watch(dueRemindersProvider);
    final upcoming = ref.watch(upcomingRemindersProvider);
    final today = ref.watch(todayProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final places = ref.watch(placesProvider).value ?? const <int, Pocket>{};
    final severalPockets = (ref.watch(pocketsProvider).value?.length ?? 1) >= 2;

    /// The second line of a bill that is not due: when it comes, and with two
    /// or more pockets, which pocket it is paid from.
    String schedule(Reminder r) {
      final pocket = severalPockets ? places[r.pocketId]?.name : null;
      return pocket == null ? scheduleLabel(r) : '${scheduleLabel(r)} · $pocket';
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Reminders',
              actions: [
                Pill(
                  label: 'Add reminder',
                  tone: PillTone.accent,
                  height: 40,
                  leading: Icon(Symbols.add_rounded, size: 20, color: c.onFill),
                  onTap: () => unawaited(context.push(Routes.newReminder)),
                ),
              ],
            ),
            Expanded(
              child: !loaded
                  ? const SizedBox.shrink()
                  : ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                        children: [
                          if (due.isEmpty && upcoming.isEmpty)
                            const MessageCard(
                              icon: Symbols.notifications_rounded,
                              title: 'No reminders yet',
                              message: 'Add a bill and the app reminds you when it is due.',
                            ),
                          if (due.isNotEmpty)
                            BandCard(
                              title: 'Due now',
                              icon: Symbols.notifications_active_rounded,
                              trailingText: '${due.length} to pay',
                              child: Padding(
                                padding: BandCard.listPadding,
                                child: Column(
                                  children: [
                                    for (var i = 0; i < due.length; i++)
                                      DueReminderRow(reminder: due[i], divider: i < due.length - 1),
                                  ],
                                ),
                              ),
                            ),
                          if (due.isNotEmpty && upcoming.isNotEmpty) const SizedBox(height: 12),
                          if (upcoming.isNotEmpty)
                            BandCard(
                              title: 'Coming up',
                              trailingText: 'Tap one to change it',
                              child: Padding(
                                padding: BandCard.listPadding,
                                child: Column(
                                  children: [
                                    for (var i = 0; i < upcoming.length; i++)
                                      ListRow(
                                        leading: EmojiTile(emoji: categories[upcoming[i].categoryId]?.emoji ?? ''),
                                        title: upcoming[i].name,
                                        subtitle: schedule(upcoming[i]),
                                        // With large text "Every month on
                                        // the 25th" wraps beside the date.
                                        wrap: true,
                                        titleMaxLines: 1,
                                        trailing: RowValue(nextLabel(upcoming[i].nextDue, today)),
                                        divider: i < upcoming.length - 1,
                                        onTap: () => unawaited(context.push(Routes.editReminder(upcoming[i].id))),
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
                              keepLastWordsTogether(
                                'On the day a bill is due you get a notification. '
                                'It comes back every day until you mark the bill '
                                'paid. The app can then add the expense for you.',
                              ),
                              style: AppText.body.copyWith(color: c.text2),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
