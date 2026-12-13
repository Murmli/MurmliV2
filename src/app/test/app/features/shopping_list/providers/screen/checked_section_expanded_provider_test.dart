import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/shopping_list/providers/screen/checked_section_expanded_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/preferences.dart';
import '../../../../../helpers/provider_container.dart';

void main() {
  group('CheckedSectionExpanded', () {
    test('build without stored value returns collapsed', () async {
      final container = createContainer(await createPreferences());

      expect(container.read(checkedSectionExpandedProvider), isFalse);
    });

    test('toggle persists the expanded state so a new container restores it, '
        'a second toggle collapses it again', () async {
      final container = createContainer(await createPreferences());

      await container.read(checkedSectionExpandedProvider.notifier).toggle();

      expect(container.read(checkedSectionExpandedProvider), isTrue);
      final restartedContainer = createContainer(await reopenPreferences());
      expect(restartedContainer.read(checkedSectionExpandedProvider), isTrue);

      await restartedContainer
          .read(checkedSectionExpandedProvider.notifier)
          .toggle();

      expect(restartedContainer.read(checkedSectionExpandedProvider), isFalse);
    });

    test('two toggles without waiting in between end collapsed and persist the '
        'collapsed state', () async {
      final container = createContainer(await createPreferences());
      final notifier = container.read(checkedSectionExpandedProvider.notifier);

      await Future.wait([notifier.toggle(), notifier.toggle()]);

      expect(container.read(checkedSectionExpandedProvider), isFalse);
      final restartedContainer = createContainer(await reopenPreferences());
      expect(restartedContainer.read(checkedSectionExpandedProvider), isFalse);
    });

    test('build with stored true returns expanded', () async {
      final container = createContainer(
        await createPreferences({
          PreferenceKeys.shoppingListCheckedExpanded: true,
        }),
      );

      expect(container.read(checkedSectionExpandedProvider), isTrue);
    });
  });
}
