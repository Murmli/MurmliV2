import 'package:material_ui/material_ui.dart';

import '../foundations/app_colors.dart';
import '../foundations/app_spacing.dart';
import '../foundations/app_typography.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({required this.initial, required this.wordmark, super.key});

  final String initial;
  final String wordmark;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      spacing: AppSpacing.space12,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(AppRadius.brandMark),
            ),
            child: Text(
              initial,
              style: AppTypography.brand.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.onPrimary,
              ),
            ),
          ),
        ),
        Text(
          wordmark,
          style: AppTypography.wordmark.copyWith(color: colors.ink),
        ),
      ],
    );
  }
}
