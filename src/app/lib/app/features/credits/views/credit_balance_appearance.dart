import 'dart:ui';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../models/credits_state.dart';
import 'credit_texts.dart';

/// Where the balance stands without a note next to it, its color tells whether
/// it may be outdated.
Color creditBalanceColor(AppColors colors, CreditsAvailable credits) =>
    credits.mayBeOutdated ? colors.inkTertiary : colors.ink;

String spokenCreditBalance(
  Translations translations,
  CreditsAvailable credits,
) => [
  spokenCreditAmount(translations, credits.snapshot.credits.balance),
  if (credits.mayBeOutdated) translations.credits.outdated.title,
].join(', ');
