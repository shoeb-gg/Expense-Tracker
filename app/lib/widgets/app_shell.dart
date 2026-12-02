import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/symbols.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'pressable.dart';

/// Height of the bottom bar (without the system navigation inset).
const double kNavBarHeight = 72;

/// The shell's branches, in the order router.dart builds them.
abstract final class ShellBranch {
  static const int home = 0;
  static const int charts = 1;
  static const int reports = 2;
  static const int reminders = 3;
  static const int settings = 4;
  static const int allExpenses = 5;
}

/// A screen behind the Insights tab.
enum InsightsView {
  charts('Charts', Symbols.donut_small_rounded, ShellBranch.charts),
  reports('Reports', Symbols.bar_chart_rounded, ShellBranch.reports),
  allExpenses('All expenses', Symbols.stacks_rounded, ShellBranch.allExpenses);

  const InsightsView(this.label, this.icon, this.branch);

  final String label;
  final IconData icon;
  final int branch;

  /// The view shown on [branch], or null when it is not an Insights screen.
  static InsightsView? ofBranch(int branch) {
    for (final v in values) {
      if (v.branch == branch) return v;
    }
    return null;
  }
}

/// The tab of the bottom bar that [branch] belongs to: 0 Home, 1 Insights
/// (Charts, Reports and All expenses), 2 Reminders, 3 Settings.
int navTabOfBranch(int branch) => switch (branch) {
  ShellBranch.home => 0,
  ShellBranch.reminders => 2,
  ShellBranch.settings => 3,
  _ => 1,
};

/// The app shell of the tabs: the tab content, the bottom bar and the
/// floating plus button that overlaps the bar by 16 px and opens Add
/// expense. Tab screens do not pad for the bar: their area already ends at
/// the bar's top edge (the plus button may overlap the last 16 px).
///
/// The bar has Home, Insights, Reminders and Settings. Insights opens a
/// small menu (Charts, Reports, All expenses) and goes where the user picks.
///
/// System Back: on any tab but Home it switches to the Home tab; on Home it
/// leaves the app. Screens pushed above the shell close first, since they
/// sit above this route.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    required this.onAdd,
    this.billsDue = false,
  });

  final StatefulNavigationShell navigationShell;
  final VoidCallback onAdd;

  /// A bill is due: the bell wears a dot.
  final bool billsDue;

  void _goBranch(int branch) => navigationShell.goBranch(
    branch,
    initialLocation: branch == navigationShell.currentIndex,
  );

  Future<void> _onTab(BuildContext context, int tab) async {
    switch (tab) {
      case 0:
        _goBranch(ShellBranch.home);
      case 1:
        final picked = await showInsightsMenu(
          context,
          current: InsightsView.ofBranch(navigationShell.currentIndex),
        );
        if (picked != null) _goBranch(picked.branch);
      case 2:
        _goBranch(ShellBranch.reminders);
      case 3:
        _goBranch(ShellBranch.settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return PopScope(
      canPop: navigationShell.currentIndex == ShellBranch.home,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) navigationShell.goBranch(ShellBranch.home);
      },
      child: _scaffold(context, c, inset),
    );
  }

  Widget _scaffold(BuildContext context, AppColors c, double inset) {
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            bottom: kNavBarHeight + inset,
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: navigationShell,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: kNavBarHeight + inset,
            child: AppNavBar(
              currentIndex: navTabOfBranch(navigationShell.currentIndex),
              billsDue: billsDue,
              onTap: (i) => unawaited(_onTab(context, i)),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            // Top-aligned in the bar and lifted 16 px: its bottom edge sits
            // 72 - (58 - 16) = 30 px above the bar's bottom.
            bottom: inset + kNavBarHeight - 42,
            child: Center(child: AddFab(onTap: onAdd)),
          ),
        ],
      ),
    );
  }
}

/// One tab of [AppNavBar].
class NavTab {
  const NavTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// The four tabs of the bar. The plus button sits between Insights and
/// Reminders.
const List<NavTab> kNavTabs = [
  NavTab('Home', Symbols.home_rounded),
  NavTab('Insights', Symbols.donut_small_rounded),
  NavTab('Reminders', Symbols.notifications_rounded),
  NavTab('Settings', Symbols.tune_rounded),
];

/// The 72 px bottom bar: `nav` fill, a 1 px `line` on top, five equal
/// columns (Home, Insights, [plus], Reminders, Settings). The active tab has
/// a 48 x 28 accentSoft pill behind a filled icon and an accent w700 label;
/// the others are text2 w600 with outlined icons. With [billsDue] the bell
/// wears a small dot.
class AppNavBar extends StatelessWidget {
  const AppNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.billsDue = false,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool billsDue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget tab(int i) {
      final t = kNavTabs[i];
      final on = i == currentIndex;
      final color = on ? c.accent : c.text2;
      final dot = i == 2 && billsDue;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: dot ? '${t.label}, bills to pay' : t.label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            child: SizedBox(
              height: kNavBarHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 48,
                        height: 28,
                        decoration: BoxDecoration(
                          color: on ? c.accentSoft : c.accentSoft.withValues(alpha: 0),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(t.icon, size: 24, color: color, fill: on ? 1 : 0),
                      ),
                      if (dot)
                        Positioned(
                          top: 0,
                          right: 9,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: c.bad,
                              shape: BoxShape.circle,
                              border: Border.all(color: c.nav, width: 2),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // "Reminders" at the largest text size is wider than its
                  // fifth of the bar: it shrinks to fit, never cuts.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        t.label,
                        maxLines: 1,
                        style: AppText.navLabel.copyWith(
                          color: color,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.nav,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: Row(
          children: [
            tab(0),
            tab(1),
            const Expanded(child: SizedBox(height: kNavBarHeight)),
            tab(2),
            tab(3),
          ],
        ),
      ),
    );
  }
}

/// Opens the Insights tab's menu just above the tab: Charts, Reports and All
/// expenses, the one on screen ([current]) ticked. Returns the pick, or null
/// when the menu is closed without one.
Future<InsightsView?> showInsightsMenu(BuildContext context, {InsightsView? current}) {
  final c = context.colors;
  return showGeneralDialog<InsightsView>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: c.scrim,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, _) => _InsightsMenu(current: current),
    transitionBuilder: (ctx, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      child: child,
    ),
  );
}

class _InsightsMenu extends StatelessWidget {
  const _InsightsMenu({required this.current});

  final InsightsView? current;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return Stack(
      children: [
        Positioned(
          left: 16,
          bottom: inset + kNavBarHeight + 8,
          width: 208,
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: 'Insights',
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: c.pop,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [popupShadow(c)],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final view in InsightsView.values)
                      SizedBox(
                        height: 48,
                        child: Pressable(
                          onTap: () => Navigator.of(context).pop(view),
                          selected: view == current,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                                Icon(view.icon, size: 22, color: c.accent, fill: view == current ? 1 : 0),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    view.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.rowTitle.copyWith(
                                      color: c.text,
                                      fontWeight: view == current ? FontWeight.w800 : FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (view == current) Icon(Symbols.check_rounded, size: 20, color: c.accent),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The 58 px round plus button (accent, 30 px add icon, glow).
class AddFab extends StatelessWidget {
  const AddFab({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox.square(
      dimension: 58,
      child: Pressable(
        onTap: onTap,
        semanticLabel: 'Add expense',
        color: c.accentFill,
        borderRadius: BorderRadius.circular(29),
        shadows: [
          accentGlowShadow(c.accentGlow),
          cssShadow(y: 2, blur: 6, color: c.shadowSm),
        ],
        child: Center(
          child: Icon(Symbols.add_rounded, size: 30, color: c.onFill),
        ),
      ),
    );
  }
}
