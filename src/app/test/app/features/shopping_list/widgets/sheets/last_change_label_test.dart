import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/widgets/sheets/last_change_label.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

ShoppingListMember _person({String name = 'Anna', bool isOwn = false}) =>
    ShoppingListMember(
      id: 'member',
      name: name,
      isOwner: false,
      isOwn: isOwn,
      isOwnershipOffered: false,
      colorIndex: isOwn ? null : 0,
    );

void main() {
  final changedAt = DateTime(2026, 2, 3, 14, 5);
  late Map<AppLocale, Translations> translations;

  setUpAll(() async {
    translations = {
      for (final locale in AppLocale.values) locale: await locale.build(),
    };
    for (final locale in AppLocale.values) {
      await initializeDateFormatting(locale.languageCode);
    }
  });

  for (final (locale, person, now, text) in [
    (
      AppLocale.de,
      _person(),
      DateTime(2026, 2, 3, 18),
      'Zuletzt geändert von Anna, heute um 14:05 Uhr',
    ),
    (
      AppLocale.de,
      _person(isOwn: true),
      DateTime(2026, 2, 4, 0, 30),
      'Zuletzt geändert von dir, gestern um 14:05 Uhr',
    ),
    (
      AppLocale.de,
      _person(name: ' '),
      DateTime(2026, 2, 5),
      'Zuletzt geändert von jemandem ohne Namen, am 03.02.2026 um 14:05 Uhr',
    ),
    (
      AppLocale.en,
      _person(),
      DateTime(2026, 2, 5),
      'Last changed by Anna, on Feb 3, 2026 at 2:05 PM',
    ),
  ]) {
    test('a change reads "$text"', () {
      expect(
        lastChangeLabel(
          translations[locale]!,
          person: person,
          changedAt: changedAt.toUtc(),
          now: now.toUtc(),
        ),
        text,
      );
    });
  }
}
