import 'package:app/app/ui_kit/components/dialogs/copyable_code.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/sample_trace_id.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: CopyableCode,
  path: '[Components]/Dialogs',
)
Widget defaultCopyableCode(BuildContext context) {
  final translations = context.t.apiError;
  return Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: Align(
      alignment: AlignmentDirectional.topCenter,
      child: CopyableCode(
        code: context.knobs.string(label: 'Code', initialValue: sampleTraceId),
        copyLabel: translations.copy,
        copiedLabel: translations.copied,
      ),
    ),
  );
}
