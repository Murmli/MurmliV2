import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

class FoundationPage extends StatelessWidget {
  const FoundationPage({required this.groups, super.key});

  final List<Widget> groups;

  @override
  Widget build(BuildContext context) => ListView.separated(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    itemCount: groups.length,
    separatorBuilder: (context, index) =>
        const SizedBox(height: AppSpacing.space32),
    itemBuilder: (context, index) => Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SizedBox(width: double.infinity, child: groups[index]),
      ),
    ),
  );
}
