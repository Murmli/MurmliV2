import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import 'field_label.dart';
import 'utf16_length_limit.dart';

const _restingBorderWidth = 1.0;
const _activeBorderWidth = 2.0;

const _outline = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(AppRadius.medium)),
);

class LabeledTextField extends HookWidget {
  const LabeledTextField({
    required this.label,
    required this.controller,
    this.placeholder,
    this.maxLength,
    this.hasError = false,
    this.keyboardType,
    this.inputFormatters = const [],
    this.textCapitalization = TextCapitalization.sentences,
    this.textInputAction,
    this.autofocus = false,
    this.onSubmitted,
    this.semanticsHint,
    super.key,
  });

  static const fieldHeight = 52.0;

  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final int? maxLength;
  final bool hasError;
  final TextInputType? keyboardType;
  final List<TextInputFormatter> inputFormatters;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final String? semanticsHint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final focusNode = useFocusNode();
    useListenable(focusNode);
    final textStyle = textTheme.bodyMedium?.copyWith(
      color: colors.ink,
      fontWeight: FontWeight.w600,
    );

    return MergeSemantics(
      child: FieldLabel(
        label: label,
        child: Container(
          height: fieldHeight,
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space16,
          ),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            shape: _outline,
            color: colors.background,
          ),
          foregroundDecoration: ShapeDecoration(
            shape: _outline.copyWith(
              side: _borderSide(colors, hasFocus: focusNode.hasFocus),
            ),
          ),
          child: Semantics(
            hint: semanticsHint,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              decoration: InputDecoration.collapsed(
                hintText: placeholder,
                hintStyle: textStyle?.copyWith(color: colors.inkTertiary),
                // Overrides the theme's 56 px minimum, which would push the text to the top.
                constraints: const BoxConstraints(),
              ),
              style: textStyle,
              cursorColor: colors.primary,
              keyboardType: keyboardType,
              textInputAction: textInputAction,
              textCapitalization: textCapitalization,
              maxLines: 1,
              inputFormatters: [
                if (maxLength case final limit?)
                  Utf16LengthLimitingFormatter(limit),
                ...inputFormatters,
              ],
              onTapOutside: (_) => focusNode.unfocus(),
              onSubmitted: onSubmitted,
            ),
          ),
        ),
      ),
    );
  }

  BorderSide _borderSide(AppColors colors, {required bool hasFocus}) {
    if (hasError) {
      return BorderSide(color: colors.categoryRed, width: _activeBorderWidth);
    }
    if (hasFocus) {
      return BorderSide(color: colors.primaryText, width: _activeBorderWidth);
    }
    return BorderSide(color: colors.line, width: _restingBorderWidth);
  }
}
