import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

class SpecimenWrap extends StatelessWidget {
  const SpecimenWrap({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.space16,
    runSpacing: AppSpacing.space16,
    children: children,
  );
}
