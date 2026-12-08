import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/views/items/measurement_unit_text.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final german = AppLocale.de.buildSync();
  late final Translations english;

  setUpAll(() async {
    english = await AppLocale.en.build();
  });

  group('measurementUnitName', () {
    test('gives every unit its own name in both languages', () {
      for (final translations in [german, english]) {
        final names = {
          for (final unit in MeasurementUnit.values)
            measurementUnitName(translations, unit),
        };

        expect(names, hasLength(MeasurementUnit.values.length));
      }
    });

    test('names the piece in the language', () {
      expect(measurementUnitName(german, MeasurementUnit.piece), 'Stück');
      expect(measurementUnitName(english, MeasurementUnit.piece), 'Piece');
    });
  });

  group('measurementUnitAbbreviation', () {
    test('gives every unit its own abbreviation', () {
      final abbreviations = {
        for (final unit in MeasurementUnit.values)
          measurementUnitAbbreviation(german, unit),
      };

      expect(abbreviations, hasLength(MeasurementUnit.values.length));
    });

    test('abbreviates the piece in the language', () {
      expect(
        measurementUnitAbbreviation(german, MeasurementUnit.piece),
        'Stk.',
      );
    });
  });
}
