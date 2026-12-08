import 'package:app/app/features/shopping_list/views/lists/open_item_count_label.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final german = AppLocale.de.buildSync();
  late final Translations english;

  setUpAll(() async {
    english = await AppLocale.en.build();
  });

  group('openItemCountLabel', () {
    test('says nothing is open for zero items', () {
      expect(openItemCountLabel(german, 0), 'Nichts offen');
      expect(openItemCountLabel(english, 0), 'Nothing open');
    });

    test('names a single open item', () {
      expect(openItemCountLabel(german, 1), '1 offen');
      expect(openItemCountLabel(english, 1), '1 open');
    });

    test('names the number of several open items', () {
      expect(openItemCountLabel(german, 5), '5 offen');
      expect(openItemCountLabel(english, 5), '5 open');
    });
  });
}
