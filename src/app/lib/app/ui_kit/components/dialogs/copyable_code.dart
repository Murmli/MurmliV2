import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_haptics.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/themes/buttons/inline_text_button_theme.dart';
import '../../hooks/use_restartable_delay.dart';

const _groupLength = 8;
const _copiedLabelDuration = Duration(seconds: 2);

class CopyableCode extends HookWidget {
  const CopyableCode({
    required this.code,
    required this.copyLabel,
    required this.copiedLabel,
    super.key,
  });

  final String code;
  final String copyLabel;
  final String copiedLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isCopied = useState(false);
    final restartCopiedLabel = useRestartableDelay(
      _copiedLabelDuration,
      () => isCopied.value = false,
    );

    Future<void> copy() async {
      unawaited(AppHaptics.selection());
      await Clipboard.setData(ClipboardData(text: code));
      if (!context.mounted) {
        return;
      }
      isCopied.value = true;
      restartCopiedLabel();
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.small)),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppSpacing.space16,
          end: AppSpacing.space8,
        ),
        child: Row(
          spacing: AppSpacing.space8,
          children: [
            Expanded(
              child: Text(
                _groupForDisplay(code),
                style: TextTheme.of(context).bodySmall?.copyWith(
                  color: colors.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            TextButtonTheme(
              data: buildInlineTextButtonTheme(colors),
              child: TextButton(
                onPressed: () => unawaited(copy()),
                child: Text(isCopied.value ? copiedLabel : copyLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _groupForDisplay(String code) => [
  for (var start = 0; start < code.length; start += _groupLength)
    code.substring(start, math.min(start + _groupLength, code.length)),
].join(' ');
