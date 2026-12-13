import 'dart:async';

import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/background_panel.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Bottom sheet',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedBottomSheet(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Bottom sheet',
      child: BackgroundPanel(
        child: SizedBox(
          width: 280,
          child: _StaticBottomSheet(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(context.t.settings.language.system),
                  onTap: () {},
                ),
                ListTile(
                  title: Text(context.t.settings.language.german),
                  onTap: () {},
                ),
                ListTile(
                  title: Text(context.t.settings.language.english),
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ],
);

class _StaticBottomSheet extends StatefulWidget {
  const _StaticBottomSheet({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_StaticBottomSheet> createState() => _StaticBottomSheetState();
}

class _StaticBottomSheetState extends State<_StaticBottomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BottomSheet(
    animationController: _controller,
    onClosing: () => unawaited(_controller.forward()),
    builder: widget.builder,
  );
}
