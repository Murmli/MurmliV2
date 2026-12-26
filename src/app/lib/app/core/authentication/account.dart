import 'package:flutter/foundation.dart';

import '../account_profile/account_profile.dart';

@immutable
class Account {
  const Account({required this.id, this.profileAtSignIn});

  final String id;

  /// What the server answered at the sign-in, `null` for a restored session or
  /// when the answer carried no readable profile. It is not kept up to date,
  /// `knownAccountProfileProvider` has the current profile.
  final AccountProfile? profileAtSignIn;
}
