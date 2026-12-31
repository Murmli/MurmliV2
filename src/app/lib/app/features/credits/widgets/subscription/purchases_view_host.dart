import 'package:auto_route/auto_route.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../core/logging/talker_provider.dart';
import '../../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../../core/purchases/subscription/purchases_account_provider.dart';
import 'purchase_results.dart';
import 'show_purchase_notice.dart';

/// Fills a page with a view of the purchases SDK, closes the page when the
/// view asks for it, and explains a failure afterwards.
class PurchasesViewHost extends HookConsumerWidget {
  const PurchasesViewHost({required this.builder, this.onClosed, super.key});

  /// The SDK keeps the callbacks of the first build.
  final Widget Function(PurchaseResults results, VoidCallback onDismiss)
  builder;

  /// Not called when the end of the session replaces the page.
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = useMemoized(
      () => PurchaseResults(
        ref.read(signedInAccountProvider),
        ref.read(purchaseReporterProvider.notifier),
        ref.read(talkerProvider),
      ),
    );
    // On iOS, building a view of the SDK before its configuration ends the app.
    final isSdkUsable = useMemoized(
      () => ref.read(purchasesAccountProvider).isSdkUsable,
    );
    final isClosed = useRef(false);

    void finish() {
      isClosed.value = true;
      onClosed?.call();
      final notice = results.notice;
      if (notice == null) {
        return;
      }
      final navigator = Navigator.of(context);
      // The navigator is locked while it pops the page.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted) {
          showPurchaseNotice(navigator.context, notice);
        }
      });
    }

    void close() {
      if (isClosed.value || !context.mounted) {
        return;
      }
      if (ModalRoute.of(context)!.isCurrent) {
        Navigator.of(context).pop();
      } else {
        // A pop would close what covers this page instead.
        context.router.removeRoute(context.routeData);
        finish();
      }
    }

    useEffect(() {
      if (!isSdkUsable) {
        WidgetsBinding.instance.addPostFrameCallback((_) => close());
      }
      return null;
    }, const []);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          finish();
        }
      },
      child: Scaffold(body: isSdkUsable ? builder(results, close) : null),
    );
  }
}
