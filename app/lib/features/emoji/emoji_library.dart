/// The emojis the app offers for a category, a pocket or an occasion: the
/// built-in library (nine groups of 18, shown as tabs), and every other
/// emoji through the "All emojis" search (see emoji_data.dart).
library;

import 'emoji_data.dart';

/// A titled group of the emoji picker.
typedef EmojiGroup = ({String title, List<String> emojis});

/// The built-in library. Every group has 18 emojis: three rows of six.
const List<EmojiGroup> emojiLibrary = [
  (
    title: 'Food',
    emojis: [
      '🥦', '🍗', '🍕', '☕', '🍰', '🍎', //
      '🍔', '🍜', '🍚', '🥗', '🍞', '🥛',
      '🍫', '🍦', '🥤', '🍳', '🧁', '🍉',
    ],
  ),
  (
    title: 'Home',
    emojis: [
      '🏠', '⚡', '🌐', '☎️', '🔥', '💧', //
      '🛋️', '🛏️', '🧹', '🧺', '🔑', '💡',
      '📺', '🧾', '🛠️', '🪴', '🚿', '🗑️',
    ],
  ),
  (
    title: 'Travel',
    emojis: [
      '🚍', '🚕', '✈️', '⛽', '🛵', '🚆', //
      '🚗', '🚲', '🛺', '🚢', '🏖️', '⛰️',
      '🏕️', '🧳', '🗺️', '🏨', '🎫', '🅿️',
    ],
  ),
  (
    title: 'Shopping',
    emojis: [
      '🛍️', '👕', '👟', '💄', '🎁', '📱', //
      '🛒', '👗', '👜', '⌚', '💍', '🕶️',
      '💻', '🎧', '📦', '🧸', '👶', '🪑',
    ],
  ),
  (
    title: 'Health',
    emojis: [
      '💊', '💪', '🧴', '🏥', '🦷', '🩺', //
      '💇', '💅', '🧘', '🏃', '🩹', '👓',
      '🧼', '🪥', '🛁', '😴', '🧠', '❤️',
    ],
  ),
  (
    title: 'Fun',
    emojis: [
      '▶️', '🍿', '🎮', '🎬', '🎵', '📚', //
      '⚽', '🏏', '🎨', '📷', '🎤', '🎲',
      '🎯', '🎣', '🏊', '🎸', '🎪', '🎢',
    ],
  ),
  (
    title: 'Events',
    emojis: [
      '🎉', '🎂', '💐', '🕌', '🎓', '💒', //
      '🎄', '🪔', '🌙', '🎆', '🥳', '👪',
      '🤝', '💌', '🕯️', '🎈', '🏆', '🎗️',
    ],
  ),
  (
    title: 'Money',
    emojis: [
      '👛', '💰', '💼', '🏢', '🏪', '💳', //
      '🏦', '🪙', '📈', '🧮', '💵', '🎒',
      '✏️', '📎', '🖨️', '📞', '🧑‍💻', '🤲',
    ],
  ),
  (
    title: 'Other',
    emojis: [
      '🐶', '🐱', '🌱', '⭐', '🧩', '🏷️', //
      '📌', '🧯', '☂️', '🌧️', '🧿', '🔧',
      '♻️', '🚬', '🍼', '🎀', '🧵', '🔒',
    ],
  ),
];

/// The index in [emojiLibrary] of the group that holds [emoji], or null when
/// it is not a built-in one (it came from the search).
int? libraryGroupOf(String emoji) {
  for (var i = 0; i < emojiLibrary.length; i++) {
    if (emojiLibrary[i].emojis.contains(emoji)) return i;
  }
  return null;
}

/// The index in [emojiLibrary] of the group called [title], or null.
int? libraryGroupNamed(String? title) {
  if (title == null) return null;
  final i = emojiLibrary.indexWhere((g) => g.title == title);
  return i < 0 ? null : i;
}

/// One emoji of the full list with the words it is found by ("birthday
/// cake").
class EmojiEntry {
  const EmojiEntry(this.emoji, this.words);

  final String emoji;

  /// Lower-case words: its name, then other names it goes by.
  final String words;
}

/// A titled part of the full list ("Food and drink").
typedef EmojiSection = ({String title, List<EmojiEntry> emojis});

/// Every emoji, by kind, in the usual keyboard order. Read from the
/// generated data the first time it is asked for.
final List<EmojiSection> allEmojiSections = [
  for (final s in emojiSections)
    (
      title: s.title,
      emojis: [
        for (final line in s.data.split('\n'))
          if (line.contains('\t')) EmojiEntry(line.substring(0, line.indexOf('\t')), line.substring(line.indexOf('\t') + 1)),
      ],
    ),
];

/// The emojis found by [query], the best first: those with a word that
/// starts with what was typed, then those that only hold it somewhere.
/// Several words must all be found ("red car"). Empty for an empty query.
List<EmojiEntry> searchEmojis(String query) {
  final asked = [
    for (final w in query.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
      if (w.isNotEmpty) w,
  ];
  if (asked.isEmpty) return const [];
  final starts = <EmojiEntry>[];
  final holds = <EmojiEntry>[];
  for (final section in allEmojiSections) {
    for (final e in section.emojis) {
      final words = e.words.split(' ');
      var all = true;
      var allStart = true;
      for (final a in asked) {
        if (words.any((w) => w.startsWith(a))) continue;
        allStart = false;
        if (!e.words.contains(a)) {
          all = false;
          break;
        }
      }
      if (!all) continue;
      (allStart ? starts : holds).add(e);
    }
  }
  return [...starts, ...holds];
}
