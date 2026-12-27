import 'package:app/app/core/account_profile/display_name_change_message.dart';
import 'package:app/app/core/account_profile/display_name_change_result.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Has a local time of its own, because on a machine in UTC the local time of
/// a real [DateTime] equals its UTC time.
class _InstantInAnotherTimeZone extends Fake implements DateTime {
  @override
  DateTime toLocal() => DateTime(2026, 12, 28, 1);
}

void main() {
  final errors = AppLocale.de.buildSync().displayName.errors;
  for (final (reason, expected) in [
    (DisplayNameInvalidReason.empty, errors.empty),
    (DisplayNameInvalidReason.tooLong, errors.tooLong(max: 40)),
    (DisplayNameInvalidReason.offensive, errors.offensive),
    (DisplayNameInvalidReason.unknown, errors.notPossible),
  ]) {
    test('displayNameChangeMessage for the rejection reason ${reason.name} '
        'names it', () {
      expect(
        displayNameChangeMessage(
          AppLocale.de.buildSync(),
          DisplayNameInvalid(reason),
        ),
        expected,
      );
    });
  }

  test('displayNameChangeMessage at the limit of the day names the next '
      'possible time in local time', () async {
    await initializeDateFormatting('de');

    final message = displayNameChangeMessage(
      AppLocale.de.buildSync(),
      DisplayNameChangeLimitReached(nextChangeAt: _InstantInAnotherTimeZone()),
    );

    expect(message, contains('Montag, 01:00 Uhr'));
  });
}
