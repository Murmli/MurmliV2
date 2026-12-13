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
    test('calls a list without items empty', () {
      expect(openItemCountLabel(german, openCount: 0, totalCount: 0), 'Leer');
      expect(openItemCountLabel(english, openCount: 0, totalCount: 0), 'Empty');
    });

    test('calls a list with only checked items all done', () {
      expect(
        openItemCountLabel(german, openCount: 0, totalCount: 3),
        'Alles erledigt',
      );
      expect(
        openItemCountLabel(english, openCount: 0, totalCount: 3),
        'All done',
      );
    });

    test('names a single open item', () {
      expect(
        openItemCountLabel(german, openCount: 1, totalCount: 2),
        '1 offen',
      );
      expect(
        openItemCountLabel(english, openCount: 1, totalCount: 2),
        '1 open',
      );
    });

    test('names the number of several open items', () {
      expect(
        openItemCountLabel(german, openCount: 5, totalCount: 5),
        '5 offen',
      );
      expect(
        openItemCountLabel(english, openCount: 5, totalCount: 5),
        '5 open',
      );
    });
  });
}
