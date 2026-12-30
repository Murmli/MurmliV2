import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/widgets/sync_status/use_settled_sync_status.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';

const _almostSettled = Duration(milliseconds: 1999);
const _rest = Duration(milliseconds: 1);

void main() {
  late SyncStatus shown;

  Future<void> change(
    WidgetTester tester,
    SyncStatus status, {
    SyncStatus initiallyShown = SyncStatus.synced,
  }) => tester.pumpWidget(
    HookBuilder(
      builder: (_) {
        shown = useSettledSyncStatus(status, initiallyShown: initiallyShown);
        return const SizedBox();
      },
    ),
  );

  for (final status in [
    SyncStatus.syncing,
    SyncStatus.waiting,
    SyncStatus.failing,
  ]) {
    testWidgets('${status.name} after synced shows only once it has lasted 2 '
        'seconds', (tester) async {
      await change(tester, SyncStatus.synced);

      await change(tester, status);
      await tester.pump(_almostSettled);
      expect(shown, SyncStatus.synced);

      await tester.pump(_rest);
      expect(shown, status);

      await change(tester, SyncStatus.synced);
      expect(shown, SyncStatus.synced);
    });
  }

  testWidgets('quick rounds one after the other never show', (tester) async {
    await change(tester, SyncStatus.synced);

    for (var round = 0; round < 3; round++) {
      await change(tester, SyncStatus.syncing);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(shown, SyncStatus.synced);
      await change(tester, SyncStatus.synced);
      await tester.pump(const Duration(milliseconds: 600));
      expect(shown, SyncStatus.synced);
    }
  });

  testWidgets('switching between busy statuses does not restart the time', (
    tester,
  ) async {
    await change(tester, SyncStatus.synced);

    await change(tester, SyncStatus.waiting);
    await tester.pump(const Duration(seconds: 1));
    await change(tester, SyncStatus.syncing);
    await tester.pump(const Duration(milliseconds: 500));
    await change(tester, SyncStatus.failing);
    await tester.pump(const Duration(milliseconds: 499));
    expect(shown, SyncStatus.synced);

    await tester.pump(_rest);
    expect(shown, SyncStatus.failing);
  });

  for (final status in [SyncStatus.offline, SyncStatus.postponed]) {
    testWidgets('${status.name} shows at once, and so does everything after it '
        'until synced', (tester) async {
      await change(tester, SyncStatus.synced);

      await change(tester, status);
      expect(shown, status);
      await change(tester, SyncStatus.syncing);
      expect(shown, SyncStatus.syncing);
      await change(tester, SyncStatus.failing);
      expect(shown, SyncStatus.failing);
      await change(tester, SyncStatus.synced);
      expect(shown, SyncStatus.synced);

      await change(tester, SyncStatus.syncing);
      expect(shown, SyncStatus.synced);
    });

    testWidgets('at the first build ${status.name} shows at once', (
      tester,
    ) async {
      await change(tester, status);

      expect(shown, status);
    });
  }

  testWidgets('at the first build a busy status waits 2 seconds', (
    tester,
  ) async {
    await change(tester, SyncStatus.waiting);
    await tester.pump(_almostSettled);
    expect(shown, SyncStatus.synced);

    await tester.pump(_rest);
    expect(shown, SyncStatus.waiting);
  });

  testWidgets('a busy status that is already shown elsewhere shows at the '
      'first build', (tester) async {
    await change(
      tester,
      SyncStatus.failing,
      initiallyShown: SyncStatus.waiting,
    );

    expect(shown, SyncStatus.failing);
  });
}
