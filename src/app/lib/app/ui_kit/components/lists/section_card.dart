import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import 'card_group.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({required this.title, required this.children, super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.space8,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space4,
          ),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextTheme.of(context).labelLarge
                  ?.copyWith(color: colors.inkSecondary),
            ),
          ),
        ),
        CardGroup(children: children),
      ],
    );
  }
}
