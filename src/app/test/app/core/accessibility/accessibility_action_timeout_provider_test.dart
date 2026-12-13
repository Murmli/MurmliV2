import 'package:app/app/core/accessibility/accessibility_action_timeout_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:talker/talker.dart';

import '../../../helpers/lifecycle.dart';

void main() {
  const channel = MethodChannel('de.murmli.app/accessibility');

  ProviderContainer createActionTimeoutContainer(
    WidgetTester tester,
    Future<Object?> Function() actionTimeout,
  ) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) => call.method == 'actionTimeout'
          ? actionTimeout()
          : throw MissingPluginException(),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    return ProviderContainer.test(
      overrides: [
        talkerProvider.overrideWithValue(
          Talker(settings: TalkerSettings(useConsoleLogs: false)),
        ),
      ],
    );
  }

  testWidgets('on Android the action timeout of the system is loaded', (
    tester,
  ) async {
    final container = createActionTimeoutContainer(tester, () async => 20000);

    container.read(accessibilityActionTimeoutProvider);
    await tester.pump();

    expect(
      container.read(accessibilityActionTimeoutProvider),
      const Duration(seconds: 20),
    );
  });

  testWidgets(
    'on Android the action timeout is read again when the app returns to the foreground',
    (tester) async {
      var milliseconds = 20000;
      final container = createActionTimeoutContainer(
        tester,
        () async => milliseconds,
      );
      container.read(accessibilityActionTimeoutProvider);
      await tester.pump();

      milliseconds = 60000;
      await changeLifecycleState(tester, AppLifecycleState.paused);
      await changeLifecycleState(tester, AppLifecycleState.resumed);
      await tester.pump();

      expect(
        container.read(accessibilityActionTimeoutProvider),
        const Duration(minutes: 1),
      );
    },
  );

  testWidgets('on iOS the action timeout stays unknown', (tester) async {
    final container = createActionTimeoutContainer(tester, () async => 20000);

    container.read(accessibilityActionTimeoutProvider);
    await tester.pump();

    expect(container.read(accessibilityActionTimeoutProvider), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a failing channel leaves the action timeout unknown', (
    tester,
  ) async {
    final container = createActionTimeoutContainer(
      tester,
      () => throw PlatformException(code: 'unavailable'),
    );

    container.read(accessibilityActionTimeoutProvider);
    await tester.pump();

    expect(container.read(accessibilityActionTimeoutProvider), isNull);
  });
}
