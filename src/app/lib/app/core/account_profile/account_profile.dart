import 'package:dart_mappable/dart_mappable.dart';

part 'account_profile.mapper.dart';

@MappableClass()
class AccountProfile with AccountProfileMappable {
  const AccountProfile({
    required this.displayName,
    required this.displayNameConfirmed,
  });

  final String displayName;

  /// `false` until the user has set or confirmed the name.
  final bool displayNameConfirmed;
}

AccountProfile? accountProfileOf(Object? user) => switch (user) {
  {
    'displayName': final String displayName,
    'displayNameConfirmed': final bool displayNameConfirmed,
  } =>
    AccountProfile(
      displayName: displayName,
      displayNameConfirmed: displayNameConfirmed,
    ),
  _ => null,
};
