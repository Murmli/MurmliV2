import 'package:flutter/foundation.dart';

import '../flavor/flavor.dart';

enum SignInProvider { email, apple, google }

SignInProvider? signInProviderOf(Flavor flavor) => switch (flavor) {
  Flavor.local => SignInProvider.email,
  Flavor.development || Flavor.production => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => SignInProvider.apple,
    TargetPlatform.android => SignInProvider.google,
    _ => null,
  },
};
