import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/motion/countdown_builder.dart';
import '../../../../../ui_kit/components/qr_code/qr_code_matrix.dart';
import '../../../../../ui_kit/components/qr_code/ringed_qr_code.dart';
import '../../../../../ui_kit/foundations/app_colors.dart';
import '../../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../../ui_kit/foundations/app_symbols.dart';
import '../duration_label.dart';

class ShownInvitation extends StatelessWidget {
  const ShownInvitation({
    required this.qrCode,
    required this.remaining,
    required this.fullValidity,
    required this.isValidityLoading,
    required this.onSendLink,
    required this.onExpired,
    super.key,
  });

  final QrCodeMatrix qrCode;

  /// `null` while the server has not told how long the invitation is valid.
  final Duration? remaining;
  final Duration? fullValidity;
  final bool isValidityLoading;
  final ValueChanged<Rect> onSendLink;
  final VoidCallback onExpired;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.invite;
    final remaining = this.remaining;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.space16,
      children: [
        Text(
          translations.hint,
          textAlign: TextAlign.center,
          style: TextTheme.of(context).bodyMedium
              ?.copyWith(color: context.colors.inkSecondary),
        ),
        if (remaining == null)
          _CodeWithValidity(
            qrCode: qrCode,
            validity: isValidityLoading ? translations.validityLoading : null,
          )
        else
          CountdownBuilder(
            remaining: remaining,
            onExpired: onExpired,
            builder: (context, remaining) => _CodeWithValidity(
              qrCode: qrCode,
              remainingFraction: switch (fullValidity) {
                final fullValidity? =>
                  remaining.inMicroseconds / fullValidity.inMicroseconds,
                null => null,
              },
              validity: translations.validFor(
                duration: durationLabel(context.t, remaining),
              ),
            ),
          ),
        Builder(
          builder: (buttonContext) => FilledButton.icon(
            onPressed: () => onSendLink(_globalRectOf(buttonContext)),
            icon: const Icon(Symbols.send_rounded),
            label: Text(translations.sendLink),
          ),
        ),
      ],
    );
  }
}

Rect _globalRectOf(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

class _CodeWithValidity extends StatelessWidget {
  const _CodeWithValidity({
    required this.qrCode,
    required this.validity,
    this.remainingFraction,
  });

  final QrCodeMatrix qrCode;
  final String? validity;
  final double? remainingFraction;

  @override
  Widget build(BuildContext context) {
    final validity = this.validity;
    return Column(
      spacing: AppSpacing.space8,
      children: [
        RingedQrCode(
          matrix: qrCode,
          semanticLabel: context.t.shoppingList.sharing.invite.qrCode,
          remainingFraction: remainingFraction,
        ),
        if (validity != null)
          Text(
            validity,
            textAlign: TextAlign.center,
            style: TextTheme.of(context).titleMedium,
          ),
      ],
    );
  }
}
