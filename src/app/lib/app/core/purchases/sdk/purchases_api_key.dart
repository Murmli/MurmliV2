import 'package:flutter/foundation.dart';

import '../../flavor/flavor.dart';

/// The public key of the app at RevenueCat. The keys of the Test Store start
/// with `test_`, and the SDK crashes a release build on purpose that uses one.
String purchasesApiKeyOf(
  Flavor flavor,
  TargetPlatform platform, {
  required bool isDebugBuild,
}) => switch ((flavor, platform)) {
  (Flavor.local, _) when isDebugBuild => 'test_YozgTKvfXHqckWmjDWOUxAObxWd',
  (Flavor.local, _) => throw UnsupportedError(
    'The local flavor has only a Test Store key, which needs a debug build.',
  ),
  (Flavor.development, _) when isDebugBuild =>
    'test_SMbAKydIAiVDcWHgzLKYBGHSSbH',
  (Flavor.development, TargetPlatform.iOS) =>
    'appl_MAnmdkNSgZKQJlAjkQmxGWirnLB',
  (Flavor.development, TargetPlatform.android) =>
    'goog_dKaKwxLNsDHWGgotUVogEZKTmWy',
  (Flavor.development, _) => throw UnsupportedError(
    'There is no store for purchases on ${platform.name}.',
  ),
  (Flavor.production, _) => throw UnimplementedError(
    'The production flavor has no purchases key until the release.',
  ),
};
