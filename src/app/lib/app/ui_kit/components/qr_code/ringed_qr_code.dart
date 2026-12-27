import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import 'qr_code_matrix.dart';
import 'qr_code_painter.dart';
import 'remaining_ring_painter.dart';

const _maximumSize = 300.0;
const _ringWidth = 6.0;

/// A QR code in a ring that shows how much of its validity remains.
class RingedQrCode extends StatelessWidget {
  const RingedQrCode({
    required this.matrix,
    required this.semanticLabel,
    this.remainingFraction,
    super.key,
  });

  final QrCodeMatrix matrix;

  /// Must not contain the content of the code.
  final String semanticLabel;

  /// Between 0 and 1. Without it there is no ring, but its space stays.
  final double? remainingFraction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final remainingFraction = this.remainingFraction;
    return Semantics(
      container: true,
      image: true,
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maximumSize),
        child: AspectRatio(
          aspectRatio: 1,
          child: CustomPaint(
            painter: remainingFraction == null
                ? null
                : RemainingRingPainter(
                    fraction: remainingFraction.clamp(0, 1),
                    color: colors.primary,
                    trackColor: colors.surfaceSecondary,
                    strokeWidth: _ringWidth,
                    cornerRadius: AppRadius.large,
                  ),
            child: Padding(
              padding: const EdgeInsetsDirectional.all(
                _ringWidth + AppSpacing.space4,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.medium),
                child: RepaintBoundary(
                  child: CustomPaint(painter: QrCodePainter(matrix)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
