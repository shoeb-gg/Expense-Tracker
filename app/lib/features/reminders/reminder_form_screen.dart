import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart' show CupertinoPicker, FixedExtentScrollController;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../data/db.dart';
import '../../router.dart';
import '../../state/providers.dart';
import '../../state/reminders.dart';
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import '../add/category_grid.dart';
import '../add/pocket_parts.dart';
import 'reminder_logic.dart';

/// The longest name of a reminder.
const int reminderNameMaxLength = 40;

/// Add reminder (`/reminders/new`) and Edit reminder (`/reminders/:id`): the
/// name, the category its expense goes in, the usual amount (optional), and
/// when it comes: daily, weekly or monthly, at a time of day.
class ReminderFormScreen extends ConsumerStatefulWidget {
  const ReminderFormScreen({super.key, this.reminderId});

  final int? reminderId;

  @override
  ConsumerState<ReminderFormScreen> createState() => _ReminderFormScreenState();
}

class _ReminderFormScreenState extends ConsumerState<ReminderFormScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  final FocusNode _amountFocus = FocusNode();

  Reminder? _editing;
  bool _seeded = false;
  bool _saving = false;

  int? _categoryId;
  int? _pocketId;
  ReminderRepeat _repeat = ReminderRepeat.monthly;
  int _weekday = DateTime.friday;
  int _monthDay = 1;
  int _minuteOfDay = 9 * 60;

  /// The name is still the one the category gave: picking another category
  /// renames it too.
  bool _nameFollowsCategory = true;

  bool get _isEdit => widget.reminderId != null;

  static const int _invalidAmount = -1;
  static const int _maxAmount = 99999999999;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _amount.addListener(_changed);
    if (!_isEdit) {
      // A new monthly reminder starts on today's day of the month.
      _monthDay = ref.read(clockProvider).now().day;
      _seeded = true;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _seed(Reminder r) {
    _editing = r;
    _seeded = true;
    _name.text = r.name;
    _amount.text = usualAmountKeys(r);
    _categoryId = r.categoryId;
    _pocketId = r.pocketId;
    _repeat = repeatOf(r);
    _weekday = r.weekday ?? _weekday;
    _monthDay = r.monthDay ?? _monthDay;
    _minuteOfDay = r.minuteOfDay;
    _nameFollowsCategory = false;
  }

  /// The typed amount in minor units; null when the field is empty;
  /// [_invalidAmount] when it is not an amount.
  int? _parsedAmount() {
    final text = _amount.text.trim();
    if (text.isEmpty) return null;
    final amount = ref.read(amountFormatProvider).parse(text);
    if (amount == null || amount <= 0 || amount > _maxAmount) return _invalidAmount;
    return amount;
  }

  /// Takes focus off the name or the amount before a sheet opens, and makes
  /// the screen forget it had it. `FocusScope.of(context).unfocus()` would
  /// not do: when the sheet closes, the screen's own scope puts focus back
  /// on the field and the keyboard opens again.
  void _dropFocus() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _pickCategory(List<ExpenseCategory> categories) async {
    _dropFocus();
    final picked = await showAppSheet<Object>(
      context,
      builder: (sheet) => AppSheet(
        title: 'Category',
        message: 'Paying the bill adds an expense here.',
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.55),
            child: SingleChildScrollView(
              child: CategoryGrid(
                categories: categories,
                selectedId: _categoryId,
                outline: 0,
                onTap: (cat) => Navigator.of(sheet).pop(cat),
                onManage: () => Navigator.of(sheet).pop(true),
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || picked == null) return;
    if (picked is ExpenseCategory) {
      setState(() {
        _categoryId = picked.id;
        if (_nameFollowsCategory || _name.text.trim().isEmpty) {
          _name.text = picked.name;
          _nameFollowsCategory = true;
        }
      });
    } else {
      unawaited(context.push(Routes.categories));
    }
  }

  Future<void> _pickWeekday() async {
    _dropFocus();
    final picked = await showOptionSheet<int>(
      context,
      title: 'Day of the week',
      options: [for (var d = 1; d <= 7; d++) SheetOption(value: d, label: weekdayNames[d - 1])],
      current: _weekday,
    );
    if (picked != null && mounted) setState(() => _weekday = picked);
  }

  Future<void> _pickMonthDay() async {
    _dropFocus();
    final picked = await showAppSheet<int>(context, builder: (sheet) => _MonthDaySheet(current: _monthDay));
    if (picked != null && mounted) setState(() => _monthDay = picked);
  }

  Future<void> _pickTime() async {
    _dropFocus();
    final picked = await showAppSheet<int>(context, builder: (sheet) => _TimeSheet(initial: _minuteOfDay));
    if (picked != null && mounted) setState(() => _minuteOfDay = picked);
  }

  Future<void> _pickPocket(List<Pocket> pockets, int current) async {
    _dropFocus();
    final picked = await showPocketSheet(context, pockets: pockets, current: current, move: false);
    if (picked != null && mounted) setState(() => _pocketId = picked);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final categoryId = _categoryId;
    final pocketId = _pocketId ?? ref.read(currentPocketIdProvider);
    final amount = _parsedAmount();
    if (name.isEmpty || categoryId == null || pocketId == null || amount == _invalidAmount || _saving) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(remindersRepoProvider);
      final editing = _editing;
      var allowed = true;
      if (editing == null) {
        // The phone asks the user once (Android 13 and later).
        allowed = await ref.read(reminderNotificationsProvider).requestPermission();
        await repo.add(
          pocketId: pocketId,
          categoryId: categoryId,
          name: name,
          amount: amount,
          repeat: _repeat,
          weekday: _weekday,
          monthDay: _monthDay,
          minuteOfDay: _minuteOfDay,
        );
      } else {
        await repo.update(
          editing.copyWith(
            pocketId: pocketId,
            categoryId: categoryId,
            name: name,
            amount: Value(amount),
            repeat: _repeat.index,
            weekday: Value(_repeat == ReminderRepeat.weekly ? _weekday : null),
            monthDay: Value(_repeat == ReminderRepeat.monthly ? _monthDay : null),
            minuteOfDay: _minuteOfDay,
          ),
        );
      }
      await ref.read(reminderActionsProvider).syncNotifications();
      if (!mounted) return;
      if (!allowed) {
        showToast(context, 'Notifications are off for this app', detail: 'The bill still shows here and on Home.');
      }
      await Navigator.of(context).maybePop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(Reminder reminder) async {
    final ok = await showAppDialog(
      context,
      title: 'Delete this reminder?',
      boldLine: reminder.name,
      quietLine: 'It will no longer remind you. Your expenses stay.',
      actionLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await ref.read(remindersRepoProvider).delete(reminder.id);
    await ref.read(reminderActionsProvider).syncNotifications();
    if (mounted) await Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = _isEdit ? 'Edit reminder' : 'Add reminder';
    if (_isEdit && !_seeded) {
      final list = ref.watch(remindersProvider).value;
      final found = list?.where((r) => r.id == widget.reminderId).firstOrNull;
      if (found != null) {
        _seed(found);
      } else {
        return Scaffold(
          backgroundColor: c.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SubHeader(title: title),
                if (list != null)
                  const Expanded(
                    child: NotFoundCard(thing: 'Reminder', icon: Symbols.notifications_rounded),
                  ),
              ],
            ),
          ),
        );
      }
    }
    final categories = ref.watch(categoriesProvider).value ?? const <ExpenseCategory>[];
    final category = categories.where((x) => x.id == _categoryId).firstOrNull;
    final pockets = ref.watch(pocketsProvider).value ?? const <Pocket>[];
    final pocketId = _pocketId ?? ref.watch(currentPocketIdProvider);
    final pocket = pockets.where((p) => p.id == pocketId).firstOrNull;
    final amount = _parsedAmount();
    final amountError = amount == _invalidAmount ? 'Type an amount, like 5000 or 2500.50.' : null;
    final canSave = _name.text.trim().isNotEmpty && category != null && amountError == null && !_saving;
    final fieldStyle = AppText.rowTitle.copyWith(
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w700,
      color: c.text,
    );
    final editing = _editing;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubHeader.form(
              title: title,
              onCancel: () => Navigator.of(context).maybePop(),
              onSave: canSave ? _save : null,
            ),
            Expanded(
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 2, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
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
                          EmojiTile(emoji: category?.emoji ?? '', size: 56, radius: 18, emojiSize: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              height: 56,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(16)),
                              child: TextField(
                                controller: _name,
                                cursorColor: c.accent,
                                textCapitalization: TextCapitalization.sentences,
                                textInputAction: TextInputAction.done,
                                inputFormatters: [LengthLimitingTextInputFormatter(reminderNameMaxLength)],
                                onChanged: (_) => _nameFollowsCategory = false,
                                style: fieldStyle,
                                decoration: InputDecoration.collapsed(
                                  hintText: 'Reminder name',
                                  hintStyle: fieldStyle.copyWith(color: c.text3),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    BandCard(
                      title: 'Category',
                      child: Padding(
                        padding: BandCard.listPadding,
                        child: ListRow(
                          leading: category == null
                              ? const IconTile(icon: Symbols.category_rounded)
                              : EmojiTile(emoji: category.emoji),
                          title: category?.name ?? 'Choose a category',
                          subtitle: 'Paying it adds an expense here',
                          // With large text the line wraps instead of
                          // ending in "...".
                          wrap: true,
                          titleMaxLines: 1,
                          trailing: const RowChevron(),
                          divider: false,
                          onTap: () => unawaited(_pickCategory(categories)),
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
                          Container(
                            height: 56,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            alignment: Alignment.centerLeft,
                            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(16)),
                            child: TextField(
                              controller: _amount,
                              focusNode: _amountFocus,
                              style: fieldStyle,
                              maxLength: 15,
                              maxLines: 1,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                              textInputAction: TextInputAction.done,
                              cursorColor: c.text,
                              decoration: InputDecoration.collapsed(
                                hintText: 'No usual amount',
                                hintStyle: fieldStyle.copyWith(color: c.text3),
                              ).copyWith(counterText: ''),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            amountError ?? 'Filled in when you mark it paid. You can change it then.',
                            style: AppText.body.copyWith(color: amountError == null ? c.text2 : c.bad),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    BandCard(
                      title: 'Repeats',
                      bandHeight: BandCard.tallBand,
                      // The title takes the room it needs; with large text
                      // the switch beside it is drawn a little smaller
                      // instead of the title ending in "...".
                      titleWidget: Row(
                        children: [
                          Text('Repeats', maxLines: 1, style: AppText.cardTitle),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: AppSegmented<ReminderRepeat>(
                                  segments: const [
                                    Segment(ReminderRepeat.daily, 'Daily'),
                                    Segment(ReminderRepeat.weekly, 'Weekly'),
                                    Segment(ReminderRepeat.monthly, 'Monthly'),
                                  ],
                                  value: _repeat,
                                  onChanged: (v) => setState(() => _repeat = v),
                                  size: SegmentedSize.compact,
                                  segmentWidth: 70,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_repeat == ReminderRepeat.monthly)
                            ListRow(
                              title: 'Day of the month',
                              trailing: RowValue(ordinal(_monthDay)),
                              height: 56,
                              onTap: () => unawaited(_pickMonthDay()),
                            ),
                          if (_repeat == ReminderRepeat.weekly)
                            ListRow(
                              title: 'Day of the week',
                              trailing: RowValue(weekdayNames[_weekday - 1]),
                              height: 56,
                              onTap: () => unawaited(_pickWeekday()),
                            ),
                          ListRow(
                            title: 'Time',
                            trailing: RowValue(timeLabel(_minuteOfDay), tabular: true),
                            height: 56,
                            onTap: () => unawaited(_pickTime()),
                          ),
                          if (pockets.length >= 2 && pocket != null)
                            ListRow(
                              title: 'Pocket',
                              trailing: RowValue('${pocket.emoji} ${pocket.name}'),
                              height: 56,
                              onTap: () => unawaited(_pickPocket(pockets, pocket.id)),
                            ),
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
                    if (editing != null) ...[
                      const SizedBox(height: 12),
                      PrimaryButton(
                        label: 'Delete reminder',
                        icon: Symbols.delete_rounded,
                        tone: ButtonTone.danger,
                        onPressed: () => unawaited(_delete(editing)),
                      ),
                    ],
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

/// "Day of the month": 1 to 31 in rows of seven; the current one is filled.
class _MonthDaySheet extends StatelessWidget {
  const _MonthDaySheet({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppSheet(
      title: 'Day of the month',
      message: 'In a shorter month it comes on the last day.',
      children: [
        LayoutBuilder(
          builder: (context, box) {
            const gap = 4.0;
            final cell = (box.maxWidth - gap * 6) / 7;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var d = 1; d <= 31; d++)
                  SizedBox(
                    width: cell,
                    height: 44,
                    child: Pressable(
                      onTap: () => Navigator.of(context).pop(d),
                      selected: d == current,
                      semanticLabel: ordinal(d),
                      color: d == current ? c.accentFill : c.tile,
                      borderRadius: BorderRadius.circular(14),
                      child: Center(
                        child: ExcludeSemantics(
                          child: Text(
                            '$d',
                            style: AppText.tabular(AppText.rowTitle).copyWith(
                              color: d == current ? c.onFill : c.text,
                              fontWeight: d == current ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// "Remind me at": three wheels (hour, minute in fives, AM or PM) and Done.
class _TimeSheet extends StatefulWidget {
  const _TimeSheet({required this.initial});

  final int initial;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late int _hour12;
  late int _minuteStep;
  late bool _pm;

  @override
  void initState() {
    super.initState();
    final h = widget.initial ~/ 60;
    _pm = h >= 12;
    _hour12 = h % 12 == 0 ? 12 : h % 12;
    _minuteStep = (widget.initial % 60) ~/ 5;
  }

  int get _value => ((_hour12 % 12) + (_pm ? 12 : 0)) * 60 + _minuteStep * 5;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = AppText.tabular(AppText.rowTitle).copyWith(fontSize: 20, height: 1.2, fontWeight: FontWeight.w700);
    Widget wheel({
      required int count,
      required int initial,
      required String Function(int) label,
      required ValueChanged<int> onChanged,
      bool loop = true,
    }) => Expanded(
      child: CupertinoPicker(
        itemExtent: 44,
        scrollController: FixedExtentScrollController(initialItem: initial),
        looping: loop,
        diameterRatio: 1.6,
        squeeze: 1.1,
        selectionOverlay: const SizedBox.shrink(),
        onSelectedItemChanged: onChanged,
        children: [
          for (var i = 0; i < count; i++)
            Center(
              child: Text(label(i), style: style.copyWith(color: c.text)),
            ),
        ],
      ),
    );
    return AppSheet(
      title: 'Remind me at',
      message: 'The notification comes around this time.',
      children: [
        SizedBox(
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The band the chosen values sit in.
              Container(
                height: 44,
                decoration: BoxDecoration(color: c.tile, borderRadius: BorderRadius.circular(14)),
              ),
              Row(
                children: [
                  wheel(
                    count: 12,
                    initial: _hour12 - 1,
                    label: (i) => '${i + 1}',
                    onChanged: (i) => setState(() => _hour12 = i + 1),
                  ),
                  wheel(
                    count: 12,
                    initial: _minuteStep,
                    label: (i) => (i * 5).toString().padLeft(2, '0'),
                    onChanged: (i) => setState(() => _minuteStep = i),
                  ),
                  wheel(
                    count: 2,
                    initial: _pm ? 1 : 0,
                    label: (i) => i == 0 ? 'AM' : 'PM',
                    onChanged: (i) => setState(() => _pm = i == 1),
                    loop: false,
                  ),
                ],
              ),
            ],
          ),
        ),
        PrimaryButton(label: 'Done', onPressed: () => Navigator.of(context).pop(_value)),
      ],
    );
  }
}
