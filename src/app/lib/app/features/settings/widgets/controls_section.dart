import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/haptics/haptics_enabled_provider.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/components/lists/switch_entry.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../../shopping_list/providers/items/longer_deletion_undo_provider.dart';

class ControlsSection extends ConsumerWidget {
  const ControlsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.controls;
    return SectionCard(
      title: translations.section,
      children: [
        SwitchEntry(
          icon: Symbols.vibration_rounded,
          title: translations.vibration,
          subtitle: translations.vibrationDescription,
          value: ref.watch(hapticsEnabledProvider),
          onChanged: (enabled) => unawaited(
            ref.read(hapticsEnabledProvider.notifier).select(enabled: enabled),
          ),
        ),
        SwitchEntry(
          icon: Symbols.undo_rounded,
          title: translations.longerUndo,
          subtitle: translations.longerUndoDescription,
          value: ref.watch(longerDeletionUndoProvider),
          onChanged: (enabled) => unawaited(
            ref
                .read(longerDeletionUndoProvider.notifier)
                .select(enabled: enabled),
          ),
        ),
      ],
    );
  }
}
