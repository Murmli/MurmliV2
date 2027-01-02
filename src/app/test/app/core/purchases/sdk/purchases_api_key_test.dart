import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/purchases/sdk/purchases_api_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('purchasesApiKeyOf', () {
    test(
      'a debug build uses the Test Store of its flavor on every platform',
      () {
        for (final platform in TargetPlatform.values) {
          expect(
            purchasesApiKeyOf(Flavor.local, platform, isDebugBuild: true),
            'test_YozgTKvfXHqckWmjDWOUxAObxWd',
          );
          expect(
            purchasesApiKeyOf(Flavor.development, platform, isDebugBuild: true),
            'test_SMbAKydIAiVDcWHgzLKYBGHSSbH',
          );
        }
      },
    );

    test('a release build of development uses the store of its platform', () {
      expect(
        purchasesApiKeyOf(
          Flavor.development,
          TargetPlatform.iOS,
          isDebugBuild: false,
        ),
        'appl_MAnmdkNSgZKQJlAjkQmxGWirnLB',
      );
      expect(
        purchasesApiKeyOf(
          Flavor.development,
          TargetPlatform.android,
          isDebugBuild: false,
        ),
        'goog_dKaKwxLNsDHWGgotUVogEZKTmWy',
      );
    });

    test('no release build gets a Test Store key', () {
      for (final flavor in Flavor.values) {
        for (final platform in TargetPlatform.values) {
          String? key;
          try {
            key = purchasesApiKeyOf(flavor, platform, isDebugBuild: false);
          } on UnsupportedError {
            // UnimplementedError is one too.
          }

          final hasStore =
              flavor == Flavor.development &&
              (platform == TargetPlatform.iOS ||
                  platform == TargetPlatform.android);
          expect(
            key,
            hasStore ? isNot(startsWith('test_')) : isNull,
            reason: '${flavor.name} on ${platform.name}',
          );
        }
      }
    });
  });
}
