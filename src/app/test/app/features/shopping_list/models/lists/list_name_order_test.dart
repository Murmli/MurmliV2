import 'package:app/app/features/shopping_list/models/lists/list_name_order.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:flutter_test/flutter_test.dart';

ShoppingListSummary summary(String name, {String id = 'id'}) =>
    ShoppingListSummary(
      id: id,
      name: name,
      openItemCount: 0,
      itemCount: 0,
      isOwned: true,
      isShared: false,
    );

List<String> sortedNames(List<String> names) => ([
  for (final name in names) summary(name),
]..sort(compareListNames)).map((summary) => summary.name).toList();

void main() {
  test('compareListNames orders ignoring case and accents', () {
    expect(
      sortedNames(['Zoo', 'ärger', 'einkauf', 'Ärger', 'Apfel', 'Äpfel']),
      ['Apfel', 'Äpfel', 'Ärger', 'ärger', 'einkauf', 'Zoo'],
    );
  });

  test('compareListNames orders lists with the same name by id', () {
    final lists = [
      summary('Wochenmarkt', id: 'b'),
      summary('Wochenmarkt', id: 'a'),
    ]..sort(compareListNames);

    expect([for (final list in lists) list.id], ['a', 'b']);
  });

  test('compareListNames sorts a ligature as its two base letters', () {
    expect(sortedNames(['Ozean', 'Œuvre']), ['Œuvre', 'Ozean']);
  });

  test('compareListNames sorts a decomposed umlaut under its base letter', () {
    expect(sortedNames(['Azur', 'A\u0308pfel']), ['A\u0308pfel', 'Azur']);
  });

  const baseLettersByAccentedLetters = {
    'a': 'àáâãäåā',
    'ae': 'æ',
    'c': 'ç',
    'e': 'èéêë',
    'i': 'ìíîï',
    'n': 'ñ',
    'o': 'òóôõöø',
    'oe': 'œ',
    'ss': 'ß',
    'u': 'ùúûü',
    'y': 'ýÿ',
  };

  for (final MapEntry(key: baseLetters, value: accentedLetters)
      in baseLettersByAccentedLetters.entries) {
    for (final accentedLetter in accentedLetters.split('')) {
      test('compareListNames treats $accentedLetter as $baseLetters', () {
        expect(
          sortedNames([
            '${baseLetters}c',
            '${accentedLetter}b',
            '${baseLetters}a',
          ]),
          ['${baseLetters}a', '${accentedLetter}b', '${baseLetters}c'],
        );
      });
    }
  }
}
