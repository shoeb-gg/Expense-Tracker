import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/db.dart';
import '../../router.dart';
import '../../state/occasions.dart';
import '../../state/providers.dart';
import '../../theme/symbols.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import 'occasion_parts.dart';

/// A group's page (`/occasions/group/:id`), opened from its card in the
/// pocket panel: "Open", the group's open occasions with what they cost so
/// far, then "Finished", the rest with what they cost in all. A row opens the
/// occasion. "New occasion" floats at the bottom and starts one in this
/// group.
class OccasionGroupScreen extends ConsumerWidget {
  const OccasionGroupScreen({super.key, required this.groupId});

  final int groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final groups = ref.watch(occasionGroupsProvider).value;
    final occasions = ref.watch(occasionsProvider).value;
    final totals = ref.watch(placeTotalsProvider).value ?? const <int, int>{};
    final fmt = ref.watch(amountFormatProvider);

    OccasionGroup? group;
    for (final g in groups ?? const <OccasionGroup>[]) {
      if (g.id == groupId) group = g;
    }
    final loaded = groups != null && occasions != null;

    if (group == null) {
      return Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SubHeader(title: 'Occasions'),
              if (loaded)
                const Expanded(
                  child: NotFoundCard(thing: 'Group', icon: Symbols.local_activity_rounded),
                ),
            ],
          ),
        ),
      );
    }

    // The newest first, as the occasions come.
    final mine = [
      for (final o in occasions ?? const <Pocket>[])
        if (o.groupId == groupId) o,
    ];
    final open = [
      for (final o in mine)
        if (o.finishedAt == null) o,
    ];
    final finished = [
      for (final o in mine)
        if (o.finishedAt != null) o,
    ];
    String sum(List<Pocket> items) => fmt.format(items.fold<int>(0, (s, o) => s + (totals[o.id] ?? 0)));

    Widget card(String title, String trailing, List<Pocket> items) => BandCard(
      title: title,
      trailingText: trailing,
      child: Padding(
        padding: BandCard.listPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++)
              OccasionListRow(occasion: items[i], divider: i < items.length - 1, markOpen: false),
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
            SubHeader(title: group.name),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(16, 2, 16, FadeDock.listRoom(context)),
                        children: [
                          if (open.isNotEmpty) card('Open', '${sum(open)} so far', open),
                          if (open.isNotEmpty && finished.isNotEmpty) const SizedBox(height: 12),
                          if (finished.isNotEmpty) card('Finished', '${sum(finished)} in all', finished),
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
                        onPressed: () => unawaited(context.push(Routes.newOccasionIn(groupId))),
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
