import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit.dart';
import 'emoji_card.dart';
import 'emoji_library.dart';

/// All emojis (`/emojis`): every emoji by kind, and a search by name
/// ("cake", "red car"). A tap picks one and goes back with it
/// (`context.push<String>(Routes.emojis)` returns the emoji).
class AllEmojisScreen extends StatefulWidget {
  const AllEmojisScreen({super.key});

  @override
  State<AllEmojisScreen> createState() => _AllEmojisScreenState();
}

class _AllEmojisScreenState extends State<AllEmojisScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();

  /// Cells in a row.
  static const int _columns = 6;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _pick(String emoji) => context.pop(emoji);

  /// The emojis in rows of six, the first and last cell on the page's
  /// margins like the rows of the forms' emoji card. Rows are built as they
  /// scroll into view.
  Widget _grid(List<EmojiEntry> emojis) => SliverList.builder(
    itemCount: (emojis.length / _columns).ceil(),
    itemBuilder: (context, row) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = row * _columns; i < (row + 1) * _columns; i++)
            if (i < emojis.length)
              EmojiCell(
                emoji: emojis[i].emoji,
                label: emojis[i].words,
                selected: false,
                onTap: () => _pick(emojis[i].emoji),
              )
            else
              const SizedBox.square(dimension: EmojiCell.size),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final query = _search.text.trim();
    final found = query.isEmpty ? null : searchEmojis(query);
    final fieldStyle = AppText.rowTitle.copyWith(fontSize: 16, height: 24 / 16, color: c.text);
    final bottom = 24 + MediaQuery.viewPaddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      backgroundColor: c.bg,
      // The list pads for the keyboard itself, so its end stays reachable.
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubHeader(title: 'All emojis'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
              child: Container(
                height: 52,
                padding: const EdgeInsets.only(left: 16, right: 6),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: liftShadows(c),
                ),
                foregroundDecoration: edgeDecoration(c, BorderRadius.circular(18)),
                child: Row(
                  children: [
                    Icon(Symbols.search_rounded, size: 22, color: c.text3),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        focusNode: _focus,
                        autofocus: true,
                        cursorColor: c.accent,
                        textInputAction: TextInputAction.search,
                        autocorrect: false,
                        style: fieldStyle,
                        decoration: InputDecoration.collapsed(
                          hintText: 'Search, like cake or bus',
                          hintStyle: fieldStyle.copyWith(color: c.text3),
                        ),
                      ),
                    ),
                    if (_search.text.isNotEmpty)
                      SizedBox.square(
                        dimension: 40,
                        child: Pressable(
                          onTap: _search.clear,
                          semanticLabel: 'Clear the search',
                          borderRadius: BorderRadius.circular(20),
                          child: Center(child: Icon(Symbols.close_rounded, size: 20, color: c.text2)),
                        ),
                      )
                    else
                      const SizedBox(width: 10),
                  ],
                ),
              ),
            ),
            Expanded(
              child: found != null && found.isEmpty
                  ? Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: MessageCard(
                          icon: Symbols.search_rounded,
                          title: 'No emoji found',
                          message: 'Try another word, like food, car or gift.',
                        ),
                      ),
                    )
                  : ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                      child: CustomScrollView(
                        // A new search starts at the top.
                        key: ValueKey<bool>(found == null),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        slivers: [
                          if (found != null)
                            SliverPadding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              sliver: _grid(found),
                            )
                          else
                            for (final section in allEmojiSections) ...[
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(18, 4, 16, 8),
                                  child: Text(section.title, style: AppText.overline.copyWith(color: c.text3)),
                                ),
                              ),
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                sliver: _grid(section.emojis),
                              ),
                            ],
                          SliverToBoxAdapter(child: SizedBox(height: bottom)),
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
