import '../../../../../../i18n/strings.g.dart';
import '../../../models/sharing/invite/invite_failure.dart';
import '../duration_label.dart';

({String title, String hint}) inviteFailureText(
  Translations translations,
  InviteFailure failure,
) {
  final errors = translations.shoppingList.sharing.invite.errors;
  final title = switch (failure.step) {
    InviteStep.sync => errors.sync.title,
    InviteStep.create => errors.create,
    InviteStep.load => errors.load,
    InviteStep.revoke => errors.revoke,
    InviteStep.share => errors.share,
  };
  return switch (failure.reason) {
    InviteFailureReason.notOwner => (
      title: errors.notOwner.title,
      hint: errors.notOwner.hint,
    ),
    InviteFailureReason.mayNotShare => (
      title: errors.mayNotShare.title,
      hint: errors.mayNotShare.hint,
    ),
    InviteFailureReason.limitReached => (
      title: errors.limitReached.title,
      hint: errors.limitReached.hint,
    ),
    InviteFailureReason.rateLimited => (
      title: title,
      hint: switch (failure.retryAfter) {
        final retryAfter? => errors.rateLimitedFor(
          duration: durationLabel(translations, retryAfter),
        ),
        null => errors.rateLimited,
      },
    ),
    InviteFailureReason.unanswered => (
      title: title,
      hint: failure.step == InviteStep.sync
          ? errors.sync.hint
          : errors.unanswered,
    ),
    InviteFailureReason.failed => (title: title, hint: errors.failed),
  };
}
