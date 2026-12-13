import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../ui_kit/components/dialogs/copyable_code.dart';
import '../../ui_kit/components/dialogs/message_dialog.dart';
import '../../ui_kit/foundations/app_symbols.dart';
import '../api/failed_api_request_trace_id_provider.dart';
import '../router/app_router_provider.dart';

class ApiErrorDialogListener extends HookConsumerWidget {
  const ApiErrorDialogListener({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDialogOpen = useRef(false);
    final navigatorKey = ref.watch(appRouterProvider).navigatorKey;
    ref.listen(failedApiRequestTraceIdProvider, (_, traceId) {
      final navigatorContext = navigatorKey.currentContext;
      if (traceId == null ||
          isDialogOpen.value ||
          navigatorContext == null ||
          !_isAppVisible()) {
        return;
      }
      isDialogOpen.value = true;
      final translations = navigatorContext.t.apiError;
      unawaited(
        showMessageDialog(
          navigatorContext,
          icon: Symbols.error_rounded,
          title: translations.title,
          message: translations.message,
          confirmLabel: translations.close,
          content: CopyableCode(
            code: traceId,
            copyLabel: translations.copy,
            copiedLabel: translations.copied,
          ),
        ).whenComplete(() => isDialogOpen.value = false),
      );
    });
    return child;
  }
}

bool _isAppVisible() => switch (WidgetsBinding.instance.lifecycleState) {
  AppLifecycleState.hidden ||
  AppLifecycleState.paused ||
  AppLifecycleState.detached => false,
  AppLifecycleState.resumed || AppLifecycleState.inactive || null => true,
};
