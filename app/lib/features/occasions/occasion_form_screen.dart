import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../data/db.dart';
import '../../router.dart';
import '../../state/occasions.dart';
import '../../state/providers.dart';
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import '../emoji/emoji_card.dart';
import '../emoji/emoji_library.dart';
import 'occasion_logic.dart';

/// New occasion (`/occasions/new`) and Edit occasion (`/occasion/:id/edit`,
/// with [occasionId]): a name, the group it belongs to (one of the user's
/// groups, or a new one typed here) and an emoji. A new occasion opens its
/// own page once saved; Edit also has "Delete occasion". A new one starts in
/// the group [groupId] when given (from a group's page).
class OccasionFormScreen extends ConsumerStatefulWidget {
  const OccasionFormScreen({super.key, this.occasionId, this.groupId});

  final int? occasionId;
  final int? groupId;

  @override
  ConsumerState<OccasionFormScreen> createState() => _OccasionFormScreenState();
}

class _OccasionFormScreenState extends ConsumerState<OccasionFormScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _groupName = TextEditingController();
  final FocusNode _groupFocus = FocusNode();
  String? _emoji;

  /// The chips to choose from: the user's groups, or the starter ones.
  List<String> _chips = const [];

  /// The chosen chip; null while a new group is being typed.
  String? _group;
  bool _newGroup = false;
  Pocket? _editing;
  bool _ready = false;
  bool _saving = false;

  bool get _isAdd => widget.occasionId == null;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _groupName.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _groupName.dispose();
    _groupFocus.dispose();
    super.dispose();
  }

  /// Fills the form once the occasions and their groups have loaded.
  void _prepare(List<Pocket> occasions, List<OccasionGroup> groups) {
    if (_ready) return;
    _ready = true;
    _chips = groups.isEmpty ? starterOccasionGroups : [for (final g in groups) g.name];
    String? groupOf(Pocket o) {
      for (final g in groups) {
        if (g.id == o.groupId) return g.name;
      }
      return null;
    }

    if (_isAdd) {
      _emoji = firstOccasionEmoji([
        for (final o in occasions)
          if (o.finishedAt == null) o.emoji,
      ]);
      String? given;
      for (final g in groups) {
        if (g.id == widget.groupId) given = g.name;
      }
      // The group it was started from; else the group of the newest
      // occasion: the next one is often like it.
      _group = given ?? (occasions.isEmpty ? null : groupOf(occasions.first)) ?? _chips.first;
      return;
    }
    for (final o in occasions) {
      if (o.id == widget.occasionId) {
        _editing = o;
        _emoji = o.emoji;
        _name.text = o.name;
        _group = groupOf(o) ?? _chips.first;
      }
    }
  }

  /// The group the occasion will be saved in ('' when none is typed yet).
  String get _groupToSave => _newGroup ? _groupName.text.trim() : (_group ?? '');

  void _choose(String chip) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _newGroup = false;
      _group = chip;
    });
  }

  void _startNewGroup() {
    setState(() => _newGroup = true);
    // Its field is built in the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _groupFocus.requestFocus();
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final emoji = _emoji;
    final group = _groupToSave;
    if (name.isEmpty || emoji == null || group.isEmpty || _saving) return;
    _saving = true;
    try {
      final repo = ref.read(occasionsRepoProvider);
      final editing = _editing;
      if (await repo.nameExists(name, exceptId: editing?.id)) {
        if (mounted) showToast(context, 'You already have an occasion called $name', bottom: 24);
        return;
      }
      final groupId = await repo.groupNamed(group);
      if (editing == null) {
        final id = await repo.add(name: name, emoji: emoji, groupId: groupId);
        // Straight to its page: the next thing is its first expense.
        if (mounted) context.pushReplacement(Routes.occasion(id));
      } else {
        await repo.update(editing.copyWith(name: name, emoji: emoji, groupId: Value(groupId)));
        if (mounted) await Navigator.of(context).maybePop();
      }
    } finally {
      _saving = false;
    }
  }

  Future<void> _delete(Pocket occasion) async {
    final router = GoRouter.of(context);
    final fmt = ref.read(amountFormatProvider);
    final count = await ref.read(expensesRepoProvider).count(occasion.id);
    if (!mounted) return;
    final expenses = expenseCount(count, fmt);
    final empty = count == 0;
    FocusManager.instance.primaryFocus?.unfocus();
    final ok = await showAppDialog(
      context,
      title: 'Delete ${occasion.name}?',
      boldLine: empty ? 'This occasion is empty.' : 'Also deletes $expenses and photos',
      boldTabular: true,
      quietLine: empty ? 'It will simply be removed.' : 'This can’t be undone.',
      tickLabel: empty ? null : 'Yes, delete $expenses',
      actionLabel: 'Delete occasion',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final repo = ref.read(occasionsRepoProvider);
    await repo.delete(occasion.id);
    // A group goes with its last occasion.
    final group = occasion.groupId;
    final groupGone = group != null && !(await repo.groups()).any((g) => g.id == group);
    if (!mounted) return;
    showToast(context, '${occasion.name} deleted');
    // The pages open, the top one (this form) last.
    final open = [for (final m in router.routerDelegate.currentConfiguration.matches) m.matchedLocation];
    final under = open.length >= 3 ? open[open.length - 3] : null;
    // This form, and the occasion's page under it.
    if (router.canPop()) router.pop();
    if (router.canPop()) router.pop();
    // And the group's page under those, now empty.
    if (groupGone && under == Routes.occasionGroup(group) && router.canPop()) router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final occasions = ref.watch(occasionsProvider).value;
    final groups = ref.watch(occasionGroupsProvider).value;
    if (occasions != null && groups != null) _prepare(occasions, groups);
    final title = _isAdd ? 'New occasion' : 'Edit occasion';
    final notFound = !_isAdd && _ready && _editing == null;
    final canSave = _ready && !notFound && _name.text.trim().isNotEmpty && _emoji != null && _groupToSave.isNotEmpty;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (notFound)
              SubHeader(title: title)
            else
              SubHeader.form(
                title: title,
                onCancel: () => Navigator.of(context).maybePop(),
                onSave: canSave ? _save : null,
              ),
            Expanded(
              child: !_ready
                  ? const SizedBox.shrink()
                  : notFound
                  ? const NotFoundCard(thing: 'Occasion', icon: Symbols.local_activity_rounded)
                  : _form(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final c = context.colors;
    final emoji = _emoji ?? '';
    final fieldStyle = AppText.bodyStrong.copyWith(fontSize: 16, height: 24 / 16, color: c.text);
    final editing = _editing;
    return ScrollConfiguration(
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
                EmojiTile(emoji: emoji, size: 56, radius: 18, emojiSize: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: _Field(
                    controller: _name,
                    hint: 'Occasion name',
                    maxLength: occasionNameMaxLength,
                    style: fieldStyle,
                    onSubmitted: _save,
                  ),
                ),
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final chip in _chips)
                      _GroupChip(label: chip, selected: !_newGroup && chip == _group, onTap: () => _choose(chip)),
                    _GroupChip(label: 'New group', selected: _newGroup, add: true, onTap: _startNewGroup),
                  ],
                ),
                if (_newGroup) ...[
                  const SizedBox(height: 12),
                  _Field(
                    controller: _groupName,
                    focusNode: _groupFocus,
                    hint: 'Group name, like Tour',
                    maxLength: occasionGroupMaxLength,
                    style: fieldStyle,
                    onSubmitted: () => FocusManager.instance.primaryFocus?.unfocus(),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'A group keeps occasions of one kind together, like all your tours.',
                  style: AppText.body.copyWith(color: c.text2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          EmojiCard(
            value: emoji,
            onChanged: (e) => setState(() => _emoji = e),
            // An emoji from the search may be in no group of the library.
            startGroup: libraryGroupOf(emoji) == null ? 'Events' : null,
          ),
          if (editing != null) ...[
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Delete occasion',
              icon: Symbols.delete_rounded,
              tone: ButtonTone.danger,
              onPressed: () => unawaited(_delete(editing)),
            ),
          ],
        ],
      ),
    );
  }
}

/// A filled text field as the forms draw it: 56 px, the page colour, radius
/// 16.
class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.maxLength,
    required this.style,
    required this.onSubmitted,
    this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final int maxLength;
  final TextStyle style;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(16)),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        cursorColor: c.accent,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
        onSubmitted: (_) => onSubmitted(),
        style: style,
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          filled: false,
          hintText: hint,
          hintStyle: style.copyWith(color: c.text3),
        ),
      ),
    );
  }
}

/// A choice chip of the Group card: 40 px, ticked and ringed when chosen;
/// [add] ("New group") wears a plus until it is.
class _GroupChip extends StatelessWidget {
  const _GroupChip({required this.label, required this.selected, required this.onTap, this.add = false});

  final String label;
  final bool selected;
  final bool add;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 40,
      child: Pressable(
        onTap: onTap,
        selected: selected,
        color: selected ? c.accentSoft : c.tile,
        borderRadius: BorderRadius.circular(20),
        border: selected ? Border.all(color: c.accent, width: 2) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Symbols.check_rounded, size: 18, color: c.accent),
                const SizedBox(width: 6),
              ] else if (add) ...[
                Icon(Symbols.add_rounded, size: 18, color: c.accent),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.pill.copyWith(color: c.text, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
