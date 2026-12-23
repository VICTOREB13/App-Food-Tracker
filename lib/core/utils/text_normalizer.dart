/// Pure Dart text normalization and token extraction utilities for local search.
class TextNormalizer {
  const TextNormalizer._();

  static const Map<String, String> _diacriticMap = {
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'ã': 'a',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'ñ': 'n',
    'ç': 'c',
  };

  static final RegExp _combiningMarks = RegExp(r'[\u0300-\u036f]');
  static final RegExp _whitespace = RegExp(r'\s+');
  static final RegExp _nonAlphanumeric = RegExp(r'[^a-z0-9]+');

  /// Trims, lowercases, strips Spanish/Latin diacritics, and collapses whitespace.
  static String normalize(String? input) {
    if (input == null || input.isEmpty) return '';
    final lowered = input.trim().toLowerCase().replaceAll(_combiningMarks, '');
    if (lowered.isEmpty) return '';

    final buffer = StringBuffer();
    for (var i = 0; i < lowered.length; i++) {
      final ch = lowered[i];
      buffer.write(_diacriticMap[ch] ?? ch);
    }

    return buffer.toString().replaceAll(_whitespace, ' ').trim();
  }

  /// Normalizes [input] and extracts unique alphanumeric tokens with length >= 2.
  static Set<String> tokenize(String? input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) return <String>{};
    return normalized
        .split(_nonAlphanumeric)
        .where((token) => token.length >= 2)
        .toSet();
  }

  /// Joins normalized non-empty pantry fields with single spaces for search indexing.
  static String buildPantrySearchText({
    required String name,
    String? brand,
    String? matchKeywords,
  }) {
    final parts = [
      normalize(name),
      normalize(brand),
      normalize(matchKeywords),
    ].where((part) => part.isNotEmpty);
    return parts.join(' ');
  }
}
