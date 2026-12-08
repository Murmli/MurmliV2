import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import 'utf16_length_limit.dart';

const _fieldHeight = 52.0;
const _labelGap = 6.0;
const _restingBorderWidth = 1.0;
const _activeBorderWidth = 2.0;

enum LabeledTextFieldShape {
  pill(
    radius: AppRadius.dialogTextField,
    horizontalPadding: AppSpacing.space20,
    isElevated: true,
  ),
  rounded(
    radius: AppRadius.medium,
    horizontalPadding: AppSpacing.space16,
    isElevated: false,
  );

  const LabeledTextFieldShape({
    required this.radius,
    required this.horizontalPadding,
    required this.isElevated,
  });

  final double radius;
  final double horizontalPadding;
  final bool isElevated;
}

class LabeledTextField extends HookWidget {
  const LabeledTextField({
    required this.label,
    required this.controller,
    this.shape = LabeledTextFieldShape.rounded,
    this.maxLength,
    this.errorText,
    this.keyboardType,
    this.inputFormatters = const [],
    this.textCapitalization = TextCapitalization.sentences,
    this.textInputAction,
    this.autofocus = false,
    this.onSubmitted,
    this.semanticsHint,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final LabeledTextFieldShape shape;
  final int? maxLength;
  final String? errorText;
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
    final borderShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(shape.radius),
      side: _borderSide(colors, hasFocus: focusNode.hasFocus),
    );

    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: _labelGap,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacing.space4,
            ),
            child: Text(
              label,
              style: textTheme.labelLarge?.copyWith(
                color: colors.inkSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            height: _fieldHeight,
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: shape.horizontalPadding,
            ),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(shape.radius),
              ),
              color: shape.isElevated ? colors.surface : colors.background,
              shadows: shape.isElevated ? colors.cardShadow : null,
            ),
            foregroundDecoration: ShapeDecoration(shape: borderShape),
            child: Semantics(
              hint: semanticsHint,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                decoration: const InputDecoration.collapsed(hintText: null),
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w600,
                ),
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
        ],
      ),
    );
  }

  BorderSide _borderSide(AppColors colors, {required bool hasFocus}) {
    if (errorText != null) {
      return BorderSide(color: colors.categoryRed, width: _activeBorderWidth);
    }
    if (hasFocus) {
      return BorderSide(color: colors.primary, width: _activeBorderWidth);
    }
    return switch (shape) {
      LabeledTextFieldShape.pill => BorderSide.none,
      LabeledTextFieldShape.rounded => BorderSide(
        color: colors.line,
        width: _restingBorderWidth,
      ),
    };
  }
}
