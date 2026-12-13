import 'package:app/app/core/haptics/haptics_enabled_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/ui_kit/foundations/app_haptics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/haptics.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';

Future<void> _playEveryLevel() async {
  await AppHaptics.selection();
  await AppHaptics.confirmation();
  await AppHaptics.threshold();
  await AppHaptics.success();
  await AppHaptics.error();
}

void main() {
  tearDown(() => AppHaptics.enabled = true);

  group('HapticsEnabled', () {
    testWidgets('without a stored value every level plays its feedback', (
      tester,
    ) async {
      final haptics = recordHaptics(tester);
      final container = createContainer(await createPreferences());

      expect(container.read(hapticsEnabledProvider), isTrue);
      await _playEveryLevel();

      expect(haptics, hasLength(5));
    });

    testWidgets('a stored opt-out silences every level from the start', (
      tester,
    ) async {
      final haptics = recordHaptics(tester);
      createContainer(
        await createPreferences({PreferenceKeys.hapticsEnabled: false}),
      ).read(hapticsEnabledProvider);

      await _playEveryLevel();

      expect(haptics, isEmpty);
    });

    testWidgets(
      'turning vibration off silences every level and persists it so a new container restores it',
      (tester) async {
        final haptics = recordHaptics(tester);
        final container = createContainer(await createPreferences());

        await container
            .read(hapticsEnabledProvider.notifier)
            .select(enabled: false);
        await _playEveryLevel();

        expect(haptics, isEmpty);
        final restartedContainer = createContainer(await reopenPreferences());
        expect(restartedContainer.read(hapticsEnabledProvider), isFalse);
      },
    );

    testWidgets('turning vibration on again plays the feedback again', (
      tester,
    ) async {
      final haptics = recordHaptics(tester);
      final container = createContainer(
        await createPreferences({PreferenceKeys.hapticsEnabled: false}),
      );

      await container
          .read(hapticsEnabledProvider.notifier)
          .select(enabled: true);
      await AppHaptics.selection();

      expect(haptics, ['HapticFeedbackType.selectionClick']);
    });
  });
}
