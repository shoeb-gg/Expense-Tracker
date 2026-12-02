import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../router.dart';
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import 'emoji_library.dart';

/// The "Emoji" card of the category, pocket and occasion forms: the built-in
/// library as tabs (one group of 18 at a time), and "Search all emojis" for
/// every other one.
///
/// It opens on the group called [startGroup], else on the group that holds
/// [value], else on the first.
class EmojiCard extends StatefulWidget {
  const EmojiCard({
    super.key,
    required this.value,
    required this.onChanged,
    this.startGroup,
  });

  /// The chosen emoji ('' for none).
  final String value;
  final ValueChanged<String> onChanged;
  final String? startGroup;

  @override
  State<EmojiCard> createState() => _EmojiCardState();
}

class _EmojiCardState extends State<EmojiCard> {
  late int _group = libraryGroupNamed(widget.startGroup) ?? libraryGroupOf(widget.value) ?? 0;
  final List<GlobalKey> _tabKeys = [for (final _ in emojiLibrary) GlobalKey()];
  final ScrollController _tabs = ScrollController();

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // The tab it opens on may be one of the later ones, out of view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bringTabIntoView(animate: false);
    });
  }

  void _bringTabIntoView({required bool animate}) {
    final tab = _tabKeys[_group].currentContext?.findRenderObject();
    if (tab == null || !_tabs.hasClients) return;
    // Only the row of tabs moves: the form around the card stays where it is.
    _tabs.position.ensureVisible(
      tab,
      alignment: 0.5,
      duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
      curve: Curves.easeOutCubic,
    );
  }

  void _show(int group) {
    setState(() => _group = group);
    // A tab half out of view slides in.
    _bringTabIntoView(animate: true);
  }

  Future<void> _searchAll() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await context.push<String>(Routes.emojis);
    if (picked == null || !mounted) return;
    widget.onChanged(picked);
    final group = libraryGroupOf(picked);
    if (group != null) _show(group);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final emojis = emojiLibrary[_group].emojis;
    return BandCard(
      title: 'Emoji',
      bodyPadding: const EdgeInsets.only(top: 12, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The tabs run to the card's edges, so a cut one shows there are
          // more to the side.
          SizedBox(
            height: 36,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: SingleChildScrollView(
                controller: _tabs,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (var i = 0; i < emojiLibrary.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      _GroupTab(
                        key: _tabKeys[i],
                        label: emojiLibrary[i].title,
                        selected: i == _group,
                        onTap: () => _show(i),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (var row = 0; row * 6 < emojis.length; row++) ...[
                  if (row > 0) const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = row * 6; i < row * 6 + 6; i++)
                        if (i < emojis.length)
                          EmojiCell(
                            emoji: emojis[i],
                            selected: emojis[i] == widget.value,
                            onTap: () => widget.onChanged(emojis[i]),
                          )
                        else
                          const SizedBox.square(dimension: EmojiCell.size),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 44,
                  child: Pressable(
                    onTap: _searchAll,
                    color: c.surface2,
                    borderRadius: BorderRadius.circular(14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Symbols.search_rounded, size: 20, color: c.text3),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Search all emojis',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.segment.copyWith(color: c.text2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A tab of the library: the group's name in a pill, filled when it is the
/// one shown.
class _GroupTab extends StatelessWidget {
  const _GroupTab({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 36,
      child: Pressable(
        onTap: onTap,
        selected: selected,
        color: selected ? c.accentFill : c.tile,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              maxLines: 1,
              style: AppText.pill.copyWith(
                color: selected ? c.onFill : c.text2,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One emoji to pick: a 44 px tile, ringed when it is the chosen one.
class EmojiCell extends StatelessWidget {
  const EmojiCell({
    super.key,
    required this.emoji,
    required this.selected,
    required this.onTap,
    this.label,
  });

  static const double size = 44;

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  /// What a screen reader says ("birthday cake"); the emoji itself when null.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox.square(
      dimension: size,
      child: Pressable(
        onTap: onTap,
        selected: selected,
        semanticLabel: label ?? emoji,
        color: selected ? c.accentSoft : c.tile,
        borderRadius: BorderRadius.circular(14),
        border: selected ? Border.all(color: c.accent, width: 2) : null,
        child: ExcludeSemantics(
          child: Center(child: Text(emoji, style: AppText.emoji.copyWith(fontSize: 22))),
        ),
      ),
    );
  }
}
