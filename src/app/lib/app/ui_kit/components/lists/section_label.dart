import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_typography.dart';

const _letterSpacing = 1.1;

class SectionLabel extends StatelessWidget {
  const SectionLabel({required this.text, this.hasDivider = false, super.key});

  final String text;
  final bool hasDivider;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasDivider)
          const Padding(
            padding: EdgeInsetsDirectional.only(top: AppSpacing.space4),
            child: Divider(),
          ),
        Semantics(
          header: true,
          label: text,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              top: AppSpacing.space12,
              bottom: AppSpacing.space4,
            ),
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.smallLabel.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: _letterSpacing,
                color: colors.inkTertiary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
