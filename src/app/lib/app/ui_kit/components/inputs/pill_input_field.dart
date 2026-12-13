import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';
import '../motion/reveal.dart';
import '../motion/reveal_transition.dart';
import 'utf16_length_limit.dart';

const _fieldHeight = 52.0;
const _buttonDiameter = 42.0;
const _disabledSendOpacity = 0.4;

class PillInputField extends HookWidget {
  const PillInputField({
    required this.hint,
    required this.label,
    required this.sendLabel,
    required this.onSubmitted,
    this.placeholder,
    this.accessory,
    this.announcement,
    this.attachLabel,
    this.onAttach,
    this.attachUnavailableHint,
    this.maxLength,
    this.initialText = '',
    super.key,
  });

  final String hint;

  /// Shown in the empty field in place of [hint]; screen readers still hear
  /// [hint].
  final String? placeholder;
  final String label;
  final String sendLabel;
  final ValueChanged<String> onSubmitted;
  final Widget? accessory;
  final String? announcement;
  final String? attachLabel;
  final VoidCallback? onAttach;

  /// Shown on a tap on the attach button while [onAttach] is null.
  final String? attachUnavailableHint;
  final int? maxLength;
  final String initialText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final controller = useTextEditingController(text: initialText);
    final focusNode = useFocusNode();
    final text = useValueListenable(controller).text;
    final hintStyle = textTheme.bodyMedium?.copyWith(color: colors.inkTertiary);
    final placeholder = this.placeholder;
    final canSend = text.trim().isNotEmpty;

    void submit() {
      if (controller.text.trim().isNotEmpty) {
        onSubmitted(controller.text);
        controller.clear();
      }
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
                      hintText: placeholder == null ? hint : null,
                      hint: placeholder == null
                          ? null
                          : Semantics(
                              label: hint,
                              excludeSemantics: true,
                              child: Text(
                                placeholder,
                                style: hintStyle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      hintStyle: hintStyle,
                      // Overrides the theme's 56 px minimum, which would push the text to the top.
                      constraints: const BoxConstraints(),
                    ),
                    style: textTheme.bodyMedium?.copyWith(color: colors.ink),
                    textInputAction: TextInputAction.send,
                    textCapitalization: TextCapitalization.sentences,
                    maxLines: 1,
                    inputFormatters: [
                      // A single-line EditableText drops "\n" before this runs.
                      FilteringTextInputFormatter.deny(
                        RegExp(r'[\r\n]+'),
                        replacementString: ' ',
                      ),
                      if (maxLength case final limit?)
                        Utf16LengthLimitingFormatter(limit),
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
                  spacing: AppSpacing.space4,
                  children: [
                    if (attachLabel case final attachText?)
                      _FieldActionButton(
                        icon: Symbols.attach_file_rounded,
                        label: attachText,
                        isActive: false,
                        onPressed: onAttach,
                        unavailableHint: attachUnavailableHint,
                      ),
                    AnimatedOpacity(
                      opacity: canSend ? 1 : _disabledSendOpacity,
                      duration: AppMotion.short(context),
                      child: _FieldActionButton(
                        icon: Symbols.arrow_upward_rounded,
                        label: sendLabel,
                        hint: label,
                        isActive: canSend,
                        onPressed: canSend ? submit : null,
                      ),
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
    this.unavailableHint,
  });

  final IconData icon;
  final String label;
  final String? hint;
  final bool isActive;
  final VoidCallback? onPressed;
  final String? unavailableHint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shownUnavailableHint = onPressed == null ? unavailableHint : null;
    return Tooltip(
      message: shownUnavailableHint ?? label,
      triggerMode: shownUnavailableHint == null ? null : TooltipTriggerMode.tap,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        button: true,
        enabled: onPressed != null,
        label: label,
        hint: shownUnavailableHint ?? hint,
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
                  size: AppIconSize.medium,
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
