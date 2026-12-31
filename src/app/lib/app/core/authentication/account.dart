import 'package:flutter/foundation.dart';

import '../account_profile/account_profile.dart';

@immutable
class Account {
  const Account({
    required this.id,
    this.isConfirmed = false,
    this.profileAtSignIn,
  });

  final String id;

  /// Whether the API answered the sign-in with this [id]. `false` for a
  /// restored session, whose id comes from the device, and never updated:
  /// `confirmedAccountIdProvider` knows whether the API confirmed it since.
  final bool isConfirmed;

  /// What the server answered at the sign-in, `null` for a restored session or
  /// when the answer carried no readable profile. It is not kept up to date,
  /// `knownAccountProfileProvider` has the current profile.
  final AccountProfile? profileAtSignIn;
}
