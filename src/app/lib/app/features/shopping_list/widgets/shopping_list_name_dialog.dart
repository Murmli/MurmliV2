import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';

const _maxNameLength = 100;

/// Asks for the name of a list and returns it trimmed, `null` when cancelled.
/// A name needs 1 to 100 characters.
Future<String?> showShoppingListNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? hint,
  String initialName = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _ShoppingListNameDialog(
    title: title,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    hint: hint,
    initialName: initialName,
  ),
);

class _ShoppingListNameDialog extends HookWidget {
  const _ShoppingListNameDialog({
    required this.title,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.hint,
    required this.initialName,
  });

  final String title;
  final String confirmLabel;
  final String cancelLabel;
  final String? hint;
  final String initialName;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final controller = useTextEditingController(text: initialName);
    useListenable(controller);
    final name = controller.text.trim();
    final buttonStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
      textStyle: WidgetStatePropertyAll(
        textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
      ),
    );
    void confirm() => Navigator.of(context).pop(name);
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(26),
      borderSide: BorderSide(color: color, width: width),
    );

    return Dialog(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.space24),
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.space12,
            children: [
              Semantics(
                header: true,
                namesRoute: true,
                child: Text(
                  title,
                  style: textTheme.headlineSmall!.copyWith(
                    fontSize: 22,
                    height: 28 / 22,
                    fontVariations: const [FontVariation.opticalSize(22)],
                  ),
                ),
              ),
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: AppSpacing.space4,
                      ),
                      child: Text(
                        context.t.shoppingList.lists.nameLabel,
                        style: textTheme.labelLarge!.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.inkSecondary,
                        ),
                      ),
                    ),
                    TextField(
                      controller: controller,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(_maxNameLength),
                      ],
                      onSubmitted: (_) {
                        if (name.isNotEmpty) {
                          confirm();
                        }
                      },
                      style: textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: colors.surface,
                        contentPadding: const EdgeInsetsDirectional.symmetric(
                          horizontal: AppSpacing.space20,
                          vertical: 15,
                        ),
                        enabledBorder: border(colors.line, 1),
                        focusedBorder: border(colors.primary, 2),
                      ),
                    ),
                  ],
                ),
              ),
              if (hint case final hint?)
                Text(
                  hint,
                  style: textTheme.bodySmall!.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  top: AppSpacing.space4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.space8,
                  children: [
                    FilledButton(
                      style: buttonStyle,
                      onPressed: name.isEmpty ? null : confirm,
                      child: Text(confirmLabel),
                    ),
                    OutlinedButton(
                      style: buttonStyle,
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(cancelLabel),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
