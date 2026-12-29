import 'package:material_ui/material_ui.dart';

import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';
import '../round_icon_button.dart';

class SubpageHeader extends StatelessWidget {
  const SubpageHeader({
    required this.title,
    required this.onBack,
    this.trailing,
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(
        top: AppSpacing.space24,
        start: AppSpacing.space16,
        end: AppSpacing.space16,
        bottom: AppSpacing.space8,
      ),
      child: Row(
        spacing: AppSpacing.space12,
        children: [
          RoundIconButton(
            icon: Symbols.arrow_back_rounded,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: onBack,
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: TextTheme.of(context).titleLarge),
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}
