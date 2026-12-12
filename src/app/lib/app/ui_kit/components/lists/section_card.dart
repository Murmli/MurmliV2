import 'package:material_ui/material_ui.dart';

import '../../foundations/app_spacing.dart';
import 'card_group.dart';
import 'section_label.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({required this.title, required this.children, super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.space4,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space4,
          ),
          child: SectionLabel(text: title),
        ),
        CardGroup(children: children),
      ],
    );
  }
}
