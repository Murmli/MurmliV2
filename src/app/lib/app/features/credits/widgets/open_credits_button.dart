import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../providers/credits_provider.dart';
import '../views/credit_balance_button.dart';

class OpenCreditsButton extends ConsumerWidget {
  const OpenCreditsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => CreditBalanceButton(
    state: ref.watch(currentCreditsProvider),
    onTap: () => unawaited(context.router.push(const CreditsRoute())),
  );
}
