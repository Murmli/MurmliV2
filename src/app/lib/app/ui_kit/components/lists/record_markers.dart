import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';
import '../../foundations/app_typography.dart';

const _maximumTextScale = 1.5;

enum RecordMarker {
  onlyOnDevice(Symbols.cloud_upload_rounded),
  awaitingAi(Symbols.hourglass_empty_rounded);

  const RecordMarker(this.symbol);

  final IconData symbol;
}

/// The states of a record as symbols, always in the order of [RecordMarker].
/// Has no semantics of its own, the widget around it names the [markers].
class RecordMarkers extends StatelessWidget {
  const RecordMarkers({required this.markers, super.key});

  final Set<RecordMarker> markers;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    // Beside the title both must fit into the tap target at the end of a row,
    // or the title would lose width.
    final size = textScaler.scale(1) < AppTypography.stackedRowTextScale
        ? AppIconSize.small
        : textScaler
              .clamp(maxScaleFactor: _maximumTextScale)
              .scale(AppIconSize.small);
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.space4,
        children: [
          for (final marker in RecordMarker.values)
            if (markers.contains(marker))
              Icon(
                marker.symbol,
                size: size,
                color: context.colors.inkTertiary,
              ),
        ],
      ),
    );
  }
}
