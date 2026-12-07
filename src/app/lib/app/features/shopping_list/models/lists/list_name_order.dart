import 'shopping_list_summary.dart';

// Precomposed letters outside this table, such as ł or š, stay unfolded.
const _baseLettersByAccentedLetter = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'æ': 'ae',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'œ': 'oe',
  'ß': 'ss',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

final _combiningDiacriticalMarks = RegExp('[\u0300-\u036f]');

String _foldToBaseLetters(String name) => name
    .toLowerCase()
    .replaceAll(_combiningDiacriticalMarks, '')
    .split('')
    .map((character) => _baseLettersByAccentedLetter[character] ?? character)
    .join();

int compareListNames(ShoppingListSummary first, ShoppingListSummary second) {
  final byBaseLetters = _foldToBaseLetters(first.name)
      .compareTo(_foldToBaseLetters(second.name));
  if (byBaseLetters != 0) {
    return byBaseLetters;
  }
  final byLowercaseName = first.name.toLowerCase().compareTo(
    second.name.toLowerCase(),
  );
  if (byLowercaseName != 0) {
    return byLowercaseName;
  }
  final byName = first.name.compareTo(second.name);
  return byName != 0 ? byName : first.id.compareTo(second.id);
}
