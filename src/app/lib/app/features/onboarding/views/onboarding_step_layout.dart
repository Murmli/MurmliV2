import 'package:material_ui/material_ui.dart';

import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';

class OnboardingStepLayout extends StatelessWidget {
  const OnboardingStepLayout({
    required this.content,
    required this.pinnedBottom,
    this.header,
    super.key,
  });

  final Widget? header;
  final Widget content;
  final Widget pinnedBottom;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ?header,
      Expanded(
        child: SafeArea(
          top: header == null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.space24,
                    header == null ? AppSpacing.space16 : AppSpacing.space8,
                    AppSpacing.space24,
                    AppSpacing.space16,
                  ),
                  child: content,
                ),
              ),
              Material(
                color: context.colors.background,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.space24,
                    AppSpacing.space12,
                    AppSpacing.space24,
                    AppSpacing.space16,
                  ),
                  child: pinnedBottom,
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
