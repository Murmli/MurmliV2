import 'package:app/app/ui_kit/components/ink_outset.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: InkOutset, path: '[Components]')
Widget defaultInkOutset(BuildContext context) {
  final textTheme = TextTheme.of(context);
  return Center(
    child: Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t.settings.crashReporting.section,
              style: textTheme.titleMedium,
            ),
            InkOutset(
              child: InkWell(
                onTap: () {},
                borderRadius: BorderRadius.circular(AppRadius.small),
                child: Padding(
                  padding: InkOutset.contentPadding,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: kMinInteractiveDimension,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.t.settings.crashReporting.send,
                            style: textTheme.bodyLarge,
                          ),
                        ),
                        const Icon(Symbols.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Divider(),
          ],
        ),
      ),
    ),
  );
}
