import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../motion/reveal.dart';
import '../motion/reveal_transition.dart';

const _fieldHeight = 52.0;
const _buttonDiameter = 42.0;

class PillInputField extends HookWidget {
  const PillInputField({
    required this.hint,
    required this.label,
    required this.sendLabel,
    required this.onSubmitted,
    this.accessory,
    this.announcement,
    this.attachLabel,
    this.onAttach,
    this.maxLength,
    this.initialText = '',
    super.key,
  });

  final String hint;
  final String label;
  final String sendLabel;
  final ValueChanged<String> onSubmitted;
  final Widget? accessory;
  final String? announcement;
  final String? attachLabel;
  final VoidCallback? onAttach;
  final int? maxLength;
  final String initialText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final controller = useTextEditingController(text: initialText);
    final focusNode = useFocusNode();
    final text = useValueListenable(controller).text;

    void submit() {
      if (controller.text.trim().isEmpty) {
        return;
      }
      onSubmitted(controller.text);
      controller.clear();
    }

    return Container(
      height: _fieldHeight,
      padding: const EdgeInsetsDirectional.only(start: 20, end: 5),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: colors.surface,
        shadows: colors.cardShadow,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (announcement case final announcementText?)
            Positioned.fill(
              child: Semantics(
                liveRegion: true,
                label: announcementText,
                child: const SizedBox.expand(),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: label,
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: InputDecoration.collapsed(
                      hintText: hint,
                      hintStyle: textTheme.bodyMedium?.copyWith(
                        color: colors.inkTertiary,
                      ),
                    ),
                    style: textTheme.bodyMedium?.copyWith(color: colors.ink),
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.sentences,
                    maxLines: 1,
                    inputFormatters: [
                      // A single-line EditableText drops "\n" before this runs.
                      FilteringTextInputFormatter.deny(
                        RegExp(r'[\r\n]+'),
                        replacementString: ' ',
                      ),
                      if (maxLength case final limit?)
                        _Utf16LengthFormatter(limit),
                    ],
                    onTapOutside: (_) => focusNode.unfocus(),
                    onEditingComplete: submit,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.space4),
              if (accessory case final accessoryWidget?)
                Reveal(
                  axis: RevealAxis.horizontal,
                  isVisible: text.isEmpty,
                  child: SizedBox(
                    height: _fieldHeight,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.space4,
                        ),
                        child: accessoryWidget,
                      ),
                    ),
                  ),
                ),
              TextFieldTapRegion(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (attachLabel case final attachText?) ...[
                      _FieldActionButton(
                        icon: Icons.attach_file,
                        label: attachText,
                        isActive: false,
                        onPressed: onAttach,
                      ),
                      const SizedBox(width: AppSpacing.space4),
                    ],
                    _FieldActionButton(
                      icon: Icons.arrow_upward_rounded,
                      label: sendLabel,
                      hint: label,
                      isActive: text.trim().isNotEmpty,
                      onPressed: text.trim().isNotEmpty ? submit : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FieldActionButton extends StatelessWidget {
  const _FieldActionButton({
    required this.icon,
    required this.label,
    required this.isActive,
    this.hint,
    this.onPressed,
  });

  final IconData icon;
  final String label;
  final String? hint;
  final bool isActive;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        button: true,
        enabled: onPressed != null,
        label: label,
        hint: hint,
        onTap: onPressed,
        excludeSemantics: true,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: isActive ? 1 : 0),
          duration: AppMotion.short(context),
          curve: AppMotion.curve,
          builder: (context, activity, _) => Material(
            color: Color.lerp(
              colors.surfaceSecondary,
              colors.primary,
              activity,
            ),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox.square(
                dimension: _buttonDiameter,
                child: Icon(
                  icon,
                  size: 20,
                  color: Color.lerp(
                    colors.inkTertiary,
                    colors.onPrimary,
                    activity,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Utf16LengthFormatter extends TextInputFormatter {
  const _Utf16LengthFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.length <= maxLength) {
      return newValue;
    }
    var end = maxLength;
    final lastKept = end > 0 ? text.codeUnitAt(end - 1) : 0;
    if (lastKept >= 0xD800 && lastKept <= 0xDBFF) {
      end--;
    }
    final selection = newValue.selection;
    return TextEditingValue(
      text: text.substring(0, end),
      selection: selection.isValid
          ? TextSelection(
              baseOffset: math.min(selection.baseOffset, end),
              extentOffset: math.min(selection.extentOffset, end),
            )
          : selection,
    );
  }
}
