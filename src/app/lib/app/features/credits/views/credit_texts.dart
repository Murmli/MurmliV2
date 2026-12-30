import '../../../../i18n/strings.g.dart';
import '../models/credit_action_kind.dart';

String creditAmountLabel(Translations translations, int amount) {
  final texts = translations.credits.amount;
  return amount < 0
      ? texts.removed(amount: -amount)
      : texts.plain(amount: amount);
}

String spokenCreditAmount(Translations translations, int amount) {
  final texts = translations.credits.spokenAmount;
  return amount < 0 ? texts.belowZero(n: -amount) : texts.plain(n: amount);
}

String creditActionLabel(Translations translations, CreditActionKind? kind) {
  final texts = translations.credits.actions;
  return switch (kind) {
    CreditActionKind.refineShoppingListItem => texts.refineShoppingListItem,
    CreditActionKind.unknown || null => texts.other,
  };
}
