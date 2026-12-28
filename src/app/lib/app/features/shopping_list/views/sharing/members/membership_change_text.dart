import '../../../../../../i18n/strings.g.dart';
import '../../../models/sharing/members/membership_change.dart';
import '../../../models/sharing/members/membership_change_state.dart';
import '../duration_label.dart';
import 'shopping_list_member_name.dart';

({String title, String message, String confirmLabel}) membershipChangeText(
  Translations translations,
  MembershipChange change,
) {
  final texts = translations.shoppingList.sharing.members;
  return switch (change) {
    LeaveList() => (
      title: texts.leaveDialog.title,
      message: texts.leaveDialog.message,
      confirmLabel: texts.leaveDialog.confirm,
    ),
    EndSharing() => (
      title: texts.endSharingDialog.title,
      message: texts.endSharingDialog.message,
      confirmLabel: texts.endSharingDialog.confirm,
    ),
    RemoveMember(:final name) => (
      title: texts.removeDialog.title(
        name: shoppingListMemberName(translations, name),
      ),
      message: texts.removeDialog.message,
      confirmLabel: texts.removeDialog.confirm,
    ),
  };
}

({String title, String hint}) membershipChangeFailureText(
  Translations translations,
  MembershipChange change,
  MembershipChangeFailureReason reason, {
  Duration? retryAfter,
}) {
  final errors = translations.shoppingList.sharing.members.errors;
  return switch (reason) {
    MembershipChangeFailureReason.notSynced => (
      title: errors.notSynced.title,
      hint: errors.notSynced.hint,
    ),
    MembershipChangeFailureReason.rateLimited => (
      title: errors.rateLimited.title,
      hint: retryAfter == null
          ? errors.rateLimited.hint
          : errors.rateLimited.hintAfter(
              duration: durationLabel(translations, retryAfter),
            ),
    ),
    MembershipChangeFailureReason.unanswered => (
      title: errors.unanswered.title,
      hint: change is LeaveList
          ? errors.unanswered.leaveHint
          : errors.unanswered.hint,
    ),
    MembershipChangeFailureReason.failed => (
      title: errors.failed.title,
      hint: errors.failed.hint,
    ),
  };
}

({String title, String message}) membershipChangeEndText(
  Translations translations,
  MembershipChangeEnd end,
) {
  final texts = translations.shoppingList.sharing.members.ended;
  return switch (end) {
    MembershipChangeEnd.leftBeforeSync => (
      title: texts.leftBeforeSync.title,
      message: texts.leftBeforeSync.message,
    ),
    MembershipChangeEnd.memberAlreadyGone => (
      title: texts.memberAlreadyGone.title,
      message: texts.memberAlreadyGone.message,
    ),
    MembershipChangeEnd.notOwner => (
      title: texts.notOwner.title,
      message: texts.notOwner.message,
    ),
    MembershipChangeEnd.ownerCannotLeave => (
      title: texts.ownerCannotLeave.title,
      message: texts.ownerCannotLeave.message,
    ),
  };
}
