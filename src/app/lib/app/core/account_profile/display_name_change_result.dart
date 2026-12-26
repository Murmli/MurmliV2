import 'package:dart_mappable/dart_mappable.dart';

part 'display_name_change_result.mapper.dart';

@MappableEnum()
enum DisplayNameInvalidReason {
  empty,
  tooLong,
  invalidCharacters,
  offensive,

  /// A reason this version of the app does not know.
  unknown,
}

@MappableClass()
sealed class DisplayNameChangeResult with DisplayNameChangeResultMappable {
  const DisplayNameChangeResult();
}

@MappableClass()
final class DisplayNameChanged extends DisplayNameChangeResult
    with DisplayNameChangedMappable {
  const DisplayNameChanged();
}

@MappableClass()
final class DisplayNameInvalid extends DisplayNameChangeResult
    with DisplayNameInvalidMappable {
  const DisplayNameInvalid(this.reason);

  final DisplayNameInvalidReason reason;
}

@MappableClass()
final class DisplayNameChangeLimitReached extends DisplayNameChangeResult
    with DisplayNameChangeLimitReachedMappable {
  const DisplayNameChangeLimitReached({required this.nextChangeAt});

  final DateTime nextChangeAt;
}

/// No answer arrived. The server may still have changed the name, repeating
/// the change is harmless.
@MappableClass()
final class DisplayNameChangeUnanswered extends DisplayNameChangeResult
    with DisplayNameChangeUnansweredMappable {
  const DisplayNameChangeUnanswered();
}

@MappableClass()
final class DisplayNameChangeFailed extends DisplayNameChangeResult
    with DisplayNameChangeFailedMappable {
  const DisplayNameChangeFailed();
}
