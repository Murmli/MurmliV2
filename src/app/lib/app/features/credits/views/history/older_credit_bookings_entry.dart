import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/compact_progress_indicator.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/credit_history_state.dart';

/// The end of the loaded bookings. Loads the next page as soon as it is built,
/// after a failure only on a tap. Needs a [Material] ancestor.
class OlderCreditBookingsEntry extends StatelessWidget {
  const OlderCreditBookingsEntry({
    required this.olderBookings,
    required this.onLoad,
    super.key,
  });

  final OlderCreditBookings olderBookings;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    if (olderBookings == OlderCreditBookings.available) {
      // In every build, because loading may start and end between two frames.
      // After the frame, because it changes the state at once.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          onLoad();
        }
      });
    }
    final texts = context.t.credits.history;
    if (olderBookings == OlderCreditBookings.failed) {
      return ListEntry(
        icon: Symbols.refresh_rounded,
        title: texts.loadOlder,
        subtitle: texts.loadOlderFailed,
        onTap: onLoad,
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space16),
      child: Center(
        child: CompactProgressIndicator(
          size: CompactProgressIndicatorSize.large,
          semanticsLabel: texts.loadingOlder,
        ),
      ),
    );
  }
}
