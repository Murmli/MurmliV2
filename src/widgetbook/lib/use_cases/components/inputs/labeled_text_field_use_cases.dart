import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/ui_kit/components/inputs/labeled_text_field.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _FieldDemo extends StatefulWidget {
  const _FieldDemo({
    required this.label,
    required this.shape,
    required this.initialText,
    this.maxLength,
    this.hasError = false,
    super.key,
  });

  final String label;
  final LabeledTextFieldShape shape;
  final String initialText;
  final int? maxLength;
  final bool hasError;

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
              shape: widget.shape,
              maxLength: widget.maxLength,
              hasError: widget.hasError,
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
  required LabeledTextFieldShape shape,
  required String initialLabel,
  String initialText = '',
  int? maxLength,
  bool hasError = false,
}) {
  final text = context.knobs.string(label: 'Text', initialValue: initialText);
  return _FieldDemo(
    key: ValueKey((text, shape)),
    label: context.knobs.string(label: 'Label', initialValue: initialLabel),
    shape: shape,
    initialText: text,
    maxLength: maxLength,
    hasError: context.knobs.boolean(label: 'Has error', initialValue: hasError),
  );
}

@widgetbook.UseCase(
  name: 'Pill',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget pillLabeledTextField(BuildContext context) => _demo(
  context,
  shape: LabeledTextFieldShape.pill,
  initialLabel: context.t.shoppingList.lists.nameLabel,
);

@widgetbook.UseCase(
  name: 'Rounded',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget roundedLabeledTextField(BuildContext context) => _demo(
  context,
  shape: LabeledTextFieldShape.rounded,
  initialLabel: context.t.shoppingList.editor.name,
);

@widgetbook.UseCase(
  name: 'Error',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget errorLabeledTextField(BuildContext context) => _demo(
  context,
  shape: LabeledTextFieldShape.rounded,
  initialLabel: context.t.shoppingList.editor.quantity,
  initialText: '0',
  hasError: true,
);

@widgetbook.UseCase(
  name: 'Max length',
  type: LabeledTextField,
  path: '[Components]/Inputs',
)
Widget maxLengthLabeledTextField(BuildContext context) => _demo(
  context,
  shape: LabeledTextFieldShape.rounded,
  initialLabel: context.t.shoppingList.lists.nameLabel,
  maxLength: context.knobs.int.input(label: 'Max length', initialValue: 100),
);
