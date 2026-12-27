import '../../../../../i18n/strings.g.dart';
import '../../models/sharing/join_list_state.dart';

({String title, String hint}) joinListFailureText(
  Translations translations,
  JoinListFailed failure,
) {
  final errors = translations.shoppingList.sharing.join.errors;
  return switch (failure.reason) {
    JoinListFailureReason.expired => (
      title: errors.expired.title,
      hint: errors.expired.hint,
    ),
    JoinListFailureReason.invalid => (
      title: errors.invalid.title,
      hint: errors.invalid.hint,
    ),
    JoinListFailureReason.unsupported => (
      title: errors.unsupported.title,
      hint: errors.unsupported.hint,
    ),
    JoinListFailureReason.listFull => (
      title: errors.listFull.title,
      hint: errors.listFull.hint,
    ),
    JoinListFailureReason.tooManySharedLists => (
      title: errors.tooManySharedLists.title,
      hint: errors.tooManySharedLists.hint,
    ),
    JoinListFailureReason.rateLimited => (
      title: errors.rateLimited.title,
      hint: switch (failure.retryAfter) {
        final retryAfter? => errors.rateLimited.hintAfter(
          n: retryAfter.inSeconds,
        ),
        null => errors.rateLimited.hint,
      },
    ),
    JoinListFailureReason.unanswered => (
      title: errors.unanswered.title,
      hint: errors.unanswered.hint,
    ),
    JoinListFailureReason.failed => (
      title: errors.failed.title,
      hint: errors.failed.hint,
    ),
  };
}
