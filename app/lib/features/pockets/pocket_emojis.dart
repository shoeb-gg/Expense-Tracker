/// The emojis a new pocket starts with, in the order they are tried: the
/// first one no pocket uses yet. All are in the built-in emoji library.
const List<String> pocketStartEmojis = [
  '👛', '💰', '🏠', '🛒', '🧺', '❤️', //
  '💼', '🏢', '💻', '🛠️', '🏪', '📦',
  '✈️', '🏖️', '🎉', '💍', '🕌', '🎓',
  '🚗', '🐶', '🌱', '📚', '🎮', '⭐',
];

/// The emoji a new pocket starts with: the first of [pocketStartEmojis] that
/// no pocket uses yet (the first of all when every one is taken).
String firstUnusedEmoji(Iterable<String> used) {
  final taken = used.toSet();
  for (final emoji in pocketStartEmojis) {
    if (!taken.contains(emoji)) return emoji;
  }
  return pocketStartEmojis.first;
}
