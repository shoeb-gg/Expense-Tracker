import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/reminders/reminder_parts.dart';
import 'reminders/reminder_notifications.dart';
import 'router.dart';
import 'state/backup.dart';
import 'state/leave_guard.dart';
import 'state/providers.dart';
import 'state/reminders.dart';
import 'theme/app_theme.dart';

/// The Flutter [ThemeMode] of a stored [AppThemeMode]. System follows the
/// phone's own dark or light setting.
ThemeMode themeModeOf(AppThemeMode mode) => switch (mode) {
  AppThemeMode.dark => ThemeMode.dark,
  AppThemeMode.light => ThemeMode.light,
  AppThemeMode.system => ThemeMode.system,
};

/// The brightness the app starts in: its own choice, or the phone's
/// ([phone]) for System. Used for the system bars before the first frame.
Brightness startBrightness(AppThemeMode mode, Brightness phone) =>
    switch (mode) {
      AppThemeMode.dark => Brightness.dark,
      AppThemeMode.light => Brightness.light,
      AppThemeMode.system => phone,
    };

/// The app: the chosen colour theme in a dark and a light version (Dark,
/// Light, or System, which follows the phone), the user's text size, and
/// the router.
class SpillTheBillsApp extends ConsumerStatefulWidget {
  const SpillTheBillsApp({super.key});

  @override
  ConsumerState<SpillTheBillsApp> createState() => _SpillTheBillsAppState();
}

class _SpillTheBillsAppState extends ConsumerState<SpillTheBillsApp> {
  /// Back on the screen: moves "today" on if the day changed while the app
  /// was away, runs the daily backup, and brings the bill notifications up
  /// to date (a new day changes them).
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () {
      ref.read(dayTickerProvider.notifier).refresh();
      unawaited(ref.read(backupProvider.notifier).maybeAutoBackup());
      unawaited(ref.read(reminderActionsProvider).syncNotifications());
    },
  );
  StreamSubscription<ReminderTap>? _reminderTaps;

  /// Schedules the bill notifications, and acts on a tap on one: the one
  /// that opened the app, and every one while it runs.
  Future<void> _startReminders() async {
    final notifications = ref.read(reminderNotificationsProvider);
    _reminderTaps = notifications.taps.listen((tap) => unawaited(_onReminderTap(tap)));
    await ref.read(reminderActionsProvider).syncNotifications();
    final tap = await notifications.launchTap();
    if (tap != null && mounted) await _onReminderTap(tap);
  }

  /// A notification was tapped: the Reminders tab, then what its button
  /// asked for ("Paid" asks whether to add the expense, as the Paid button
  /// there does; "Skip this time" skips).
  /// An expense being added or edited asks "Discard?" first; "Keep
  /// editing" stays there (a skip is still done).
  Future<void> _onReminderTap(ReminderTap tap) async {
    if (tap.action == ReminderTapAction.skip) {
      unawaited(ref.read(reminderActionsProvider).markDone(tap.reminderId));
    }
    if (!await ref.read(leaveGuardProvider).mayLeave() || !mounted) return;
    final router = ref.read(routerProvider);
    router.go(Routes.reminders);
    if (tap.action != ReminderTapAction.paid) return;
    final reminder = await ref.read(remindersRepoProvider).get(tap.reminderId);
    // The sheet opens over Reminders, once that is on screen.
    await WidgetsBinding.instance.endOfFrame;
    final navigator = router.routerDelegate.navigatorKey.currentContext;
    if (reminder == null || !mounted || navigator == null || !navigator.mounted) return;
    await payReminder(navigator, ref, reminder);
  }

  @override
  void initState() {
    super.initState();
    // Tell Android the app's choice at start-up, so the launch screen of the
    // next cold start matches it (changes are sent in build).
    unawaited(
      ref.read(nightModeProvider).apply(ref.read(settingsProvider).themeMode),
    );
    // The daily backup, once the first screen is up (it does nothing unless
    // the user signed in to Google Drive backup).
    _lifecycle;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(backupProvider.notifier).maybeAutoBackup());
      unawaited(_startReminders());
    });
  }

  @override
  void dispose() {
    unawaited(_reminderTaps?.cancel());
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mood = ref.watch(settingsProvider.select((s) => s.mood));
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final scale = ref.watch(settingsProvider.select((s) => s.textScale));
    final fallback = ref.watch(fontFallbackProvider);
    final router = ref.watch(routerProvider);
    ref.listen(settingsProvider.select((s) => s.themeMode), (_, next) {
      unawaited(ref.read(nightModeProvider).apply(next));
    });
    // Reminders changed from anywhere (a restore, a deleted pocket or
    // category): the phone's notifications follow.
    ref.listen(remindersProvider, (_, _) {
      unawaited(ref.read(reminderActionsProvider).syncNotifications());
    });
    return MaterialApp.router(
      title: 'Spill the Bills',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(
        mood,
        brightness: Brightness.light,
        fontFamilyFallback: fallback,
      ),
      darkTheme: buildAppTheme(
        mood,
        brightness: Brightness.dark,
        fontFamilyFallback: fallback,
      ),
      themeMode: themeModeOf(mode),
      routerConfig: router,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        // The builder sits below the theme, so this is the brightness the
        // app is really drawn in (System has been resolved by now): the
        // status and navigation bar icons follow it.
        value: systemBarsStyle(
          mood,
          brightness: Theme.of(context).brightness,
        ),
        child: MediaQuery(
          // The app's own text size setting replaces the phone's scale: the
          // layouts are designed at fixed sizes for the five steps.
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
