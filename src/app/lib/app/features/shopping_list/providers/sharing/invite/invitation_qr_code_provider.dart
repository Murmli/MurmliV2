import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:qr/qr.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../../ui_kit/components/qr_code/qr_code_matrix.dart';
import 'remembered_invitations_provider.dart';

part 'invitation_qr_code_provider.g.dart';

/// Holds the secret like the link: never pass the matrix into a state or a
/// log.
@riverpod
QrCodeMatrix? invitationQrCode(Ref ref, String listId) {
  final link = ref.watch(
    rememberedInvitationsProvider.select(
      (invitations) => invitations[listId]?.link,
    ),
  );
  if (link == null) {
    return null;
  }
  final image = QrImage(QrCode(payload: QrPayload.fromString(link)));
  return QrCodeMatrix(moduleCount: image.moduleCount, isDark: image.isDark);
}
