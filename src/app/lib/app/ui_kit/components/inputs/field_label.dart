import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

const _labelGap = 6.0;

class FieldLabel extends StatelessWidget {
  const FieldLabel({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _labelGap,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space4,
          ),
          child: Text(
            label,
            style: TextTheme.of(context).labelLarge?.copyWith(
              color: context.colors.inkSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        child,
      ],
    );
  }
}
