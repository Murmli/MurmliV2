import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

class SectionLabel extends StatelessWidget {
  const SectionLabel({required this.text, this.hasDivider = false, super.key});

  final String text;
  final bool hasDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasDivider)
          const Padding(
            padding: EdgeInsetsDirectional.only(top: AppSpacing.space4),
            child: Divider(),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.only(
            top: AppSpacing.space12,
            bottom: AppSpacing.space4,
          ),
          child: Semantics(
            header: true,
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextTheme.of(context).labelLarge
                  ?.copyWith(color: context.colors.inkSecondary),
            ),
          ),
        ),
      ],
    );
  }
}
