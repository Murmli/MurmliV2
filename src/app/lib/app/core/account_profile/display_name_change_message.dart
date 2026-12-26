import '../../../i18n/strings.g.dart';
import 'display_name_change_result.dart';

/// In UTF-16 code units, like the limit of the server.
const maxDisplayNameLength = 40;

/// The error to show at the field, `null` after a successful change.
String? displayNameChangeMessage(
  Translations translations,
  DisplayNameChangeResult result,
) {
  final errors = translations.displayName.errors;
  return switch (result) {
    DisplayNameChanged() => null,
    DisplayNameInvalid(:final reason) => switch (reason) {
      DisplayNameInvalidReason.empty => errors.empty,
      DisplayNameInvalidReason.tooLong => errors.tooLong(
        max: maxDisplayNameLength,
      ),
      DisplayNameInvalidReason.invalidCharacters => errors.invalidCharacters,
      DisplayNameInvalidReason.offensive => errors.offensive,
      DisplayNameInvalidReason.unknown => errors.notPossible,
    },
    DisplayNameChangeLimitReached(:final nextChangeAt) => errors.changeLimit(
      nextChangeAt: nextChangeAt.toLocal(),
    ),
    DisplayNameChangeUnanswered() => errors.unreachable,
    DisplayNameChangeFailed() => errors.failed,
  };
}
