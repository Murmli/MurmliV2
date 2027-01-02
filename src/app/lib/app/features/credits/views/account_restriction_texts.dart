import '../../../../i18n/strings.g.dart';
import '../models/restriction/account_restriction.dart';
import '../models/restriction/restricted_action.dart';

String accountRestrictionTitle(
  Translations translations,
  RestrictedAction action,
) {
  final titles = translations.accountRestriction.titles;
  return switch (action) {
    RestrictedAction.write => titles.write,
    RestrictedAction.share => titles.share,
    RestrictedAction.takeOverOwnership => titles.takeOverOwnership,
  };
}

String accountRestrictionMessage(
  Translations translations,
  AccountRestriction restriction,
) {
  final messages = translations.accountRestriction.messages;
  return switch (restriction) {
    AccountRestriction.refundLocked => messages.refundLocked,
    AccountRestriction.purchaseConfirming => messages.purchaseConfirming,
    AccountRestriction.withoutSubscription => messages.withoutSubscription,
    AccountRestriction.withCredits => messages.withCredits,
    AccountRestriction.general => messages.general,
  };
}
