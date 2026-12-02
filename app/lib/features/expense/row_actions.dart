import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/days.dart';
import '../../data/db.dart';
import '../../router.dart';
import '../../state/budgets.dart';
import '../../state/providers.dart';
import '../../widgets/kit.dart';
import '../home/home_list.dart';
import '../home/quick_menu.dart';
import 'delete_expense.dart';

/// The box of [context]'s widget on screen, or null when it is not laid out.
Rect? screenBoxOf(BuildContext? context) {
  final object = context?.findRenderObject();
  if (object is! RenderBox || !object.attached) return null;
  return object.localToGlobal(Offset.zero) & object.size;
}

/// What a row of an expense does, wherever day cards are shown (Home, an
/// occasion's page, All expenses): a tap opens its details; a hold lifts the
/// row and offers Edit, Delete and Details, and Budget when the row wears a
/// budget ring.
///
/// [rowContext] is the row's own context (its box is where the menu opens).
/// [tag] is the row's tag, drawn again on the lifted copy. With [ring] the
/// copy wears the budget ring of its category, as Home's rows do.
Future<void> onExpenseRow(
  BuildContext context,
  WidgetRef ref,
  Expense expense,
  BuildContext rowContext, {
  required bool held,
  String? tag,
  bool ring = true,
}) async {
  if (!held) {
    if (SwipeArea.swipedRecently(rowContext)) return;
    unawaited(context.push(Routes.expense(expense.id)));
    return;
  }
  final rect = screenBoxOf(rowContext);
  if (rect == null) return;
  final category = ref.read(categoriesByIdProvider)[expense.categoryId];
  final fmt = ref.read(amountFormatProvider);
  final month = (pocketId: expense.pocketId, monthStart: monthStartOfDay(expense.day));
  final budget = ring ? ref.read(budgetUsesProvider(month))[expense.categoryId] : null;
  final action = await showQuickMenu(
    context,
    rowRect: rect,
    budget: budget != null,
    row: HomeExpenseRow(expense: expense, category: category, budget: budget, tag: tag, format: fmt, divider: false),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case QuickAction.edit:
      unawaited(context.push(Routes.editExpense(expense.id)));
    case QuickAction.details:
      unawaited(context.push(Routes.expense(expense.id)));
    case QuickAction.delete:
      await deleteExpenseWithUndo(context, ref, expense);
    case QuickAction.budget:
      openBudget(context, expense);
  }
}

/// Opens the budget page of [expense]'s category, in its pocket and month.
void openBudget(BuildContext context, Expense expense) =>
    unawaited(context.push(Routes.budget(expense.categoryId, pocket: expense.pocketId, day: expense.day)));
