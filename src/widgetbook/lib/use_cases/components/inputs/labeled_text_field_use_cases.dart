import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/ui_kit/components/inputs/labeled_text_field.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/account/sample_display_name.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _FieldDemo extends StatefulWidget {
  const _FieldDemo({
    required this.label,
    required this.initialText,
    this.maxLength,
    this.hasError = false,
    this.errorText,
  });

  final String label;
  final String initialText;
  final int? maxLength;
  final bool hasError;
  final String? errorText;

  @override
  State<_FieldDemo> createState() => _FieldDemoState();
}

class _FieldDemoState extends State<_FieldDemo> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: Align(
        alignment: AlignmentDirectional.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.space8,
          children: [
            LabeledTextField(
              label: widget.label,
              controller: _controller,
              maxLength: widget.maxLength,
              hasError: widget.hasError,
              errorText: widget.errorText,
            ),
            if (widget.hasError)
              Text(
                context.t.shoppingList.editor.invalidQuantity(max: maxQuantity),
                style: TextTheme.of(context).labelLarge
                    ?.copyWith(color: context.colors.categoryRed),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _demo(
  BuildContext context, {
  required String initialLabel,
  String initialText = '',
  int? maxLength,
  bool hasError = false,
  String? errorText,
}) => _FieldDemo(
  initialText: context.knobs.string(label: 'Text', initialValue: initialText),
  label: context.knobs.string(label: 'Label', initialValue: initialLabel),
  maxLength: maxLength,
  errorText: errorText,
  hasError: context.knobs.boolean(label: 'Has error', initialValue: hasError),
);

@widgetbook.UseCase(
  name: 'Default',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget defaultLabeledTextField(BuildContext context) =>
    _demo(context, initialLabel: context.t.shoppingList.editor.name);

@widgetbook.UseCase(
  name: 'Error',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget errorLabeledTextField(BuildContext context) => _demo(
  context,
  initialLabel: context.t.shoppingList.editor.quantity,
  initialText: '0',
  hasError: true,
);

@widgetbook.UseCase(
  name: 'Error text',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget errorTextLabeledTextField(BuildContext context) => _demo(
  context,
  initialLabel: context.t.displayName.label,
  initialText: sampleDisplayName,
  errorText: context.t.displayName.errors.offensive,
);

@widgetbook.UseCase(
  name: 'Max length',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget maxLengthLabeledTextField(BuildContext context) => _demo(
  context,
  initialLabel: context.t.shoppingList.lists.nameLabel,
  maxLength: context.knobs.int.input(label: 'Max length', initialValue: 100),
);
