import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_view.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

Future<void> _pumpSheet(
  WidgetTester tester, {
  SyncStatus status = SyncStatus.synced,
  int waitingChangeCount = 0,
  DateTime? lastSyncedAt,
  bool isSyncing = false,
  VoidCallback? onSyncNow,
}) => pumpView(
  tester,
  SyncStatusView(
    status: status,
    waitingChangeCount: waitingChangeCount,
    lastSyncedAt: lastSyncedAt,
    now: DateTime(2026, 12, 24, 18),
    isSyncing: isSyncing,
    onSyncNow: onSyncNow,
  ),
);

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  group('SyncStatusView', () {
    for (final (status, symbol, tone, title, hint) in const [
      (
        SyncStatus.synced,
        Symbols.cloud_done_rounded,
        IconTileTone.neutral,
        'Alles abgeglichen',
        'Deine Daten sind auf dem neuesten Stand.',
      ),
      (
        SyncStatus.syncing,
        Symbols.cloud_sync_rounded,
        IconTileTone.neutral,
        'Gleicht gerade ab',
        'Murmli holt und sendet gerade Änderungen.',
      ),
      (
        SyncStatus.waiting,
        Symbols.cloud_upload_rounded,
        IconTileTone.brand,
        'Änderungen warten',
        'Sie sind auf diesem Gerät gespeichert und werden automatisch gesendet.',
      ),
      (
        SyncStatus.offline,
        Symbols.cloud_off_rounded,
        IconTileTone.brand,
        'Offline',
        'Alles ist auf diesem Gerät gespeichert und wird später gesendet.',
      ),
      (
        SyncStatus.failing,
        Symbols.cloud_alert_rounded,
        IconTileTone.brand,
        'Nicht abgeglichen',
        'Der Abgleich klappt gerade nicht. Deine Änderungen sind auf diesem Gerät gespeichert.',
      ),
      (
        SyncStatus.postponed,
        Symbols.cloud_alert_rounded,
        IconTileTone.brand,
        'Nicht abgeglichen',
        'Der Server braucht gerade eine Pause, danach geht der Abgleich automatisch weiter. Deine Änderungen sind auf diesem Gerät gespeichert.',
      ),
    ]) {
      testWidgets('${status.name} shows its symbol and explains itself in one '
          'live region', (tester) async {
        final handle = tester.ensureSemantics();

        await _pumpSheet(tester, status: status);

        final tile = tester.widget<IconTile>(find.byType(IconTile).first);
        expect((tile.icon, tile.tone), (symbol, tone));
        expect(
          tester.getSemantics(find.text(title)),
          isSemantics(label: '$title\n$hint', isLiveRegion: true),
        );
        handle.dispose();
      });
    }

    testWidgets('it names the number of waiting changes and the last sync', (
      tester,
    ) async {
      await _pumpSheet(
        tester,
        status: SyncStatus.waiting,
        waitingChangeCount: 2,
        lastSyncedAt: DateTime(2026, 12, 24, 14, 5).toUtc(),
      );

      expect(_valueOf('Wartende Änderungen', '2'), findsOneWidget);
      expect(_valueOf('Zuletzt abgeglichen', 'heute, 14:05'), findsOneWidget);
    });

    testWidgets(
      'without waiting changes and before the first sync it says so',
      (tester) async {
        await _pumpSheet(tester);

        expect(_valueOf('Wartende Änderungen', 'Keine'), findsOneWidget);
        expect(_valueOf('Zuletzt abgeglichen', 'Noch nicht'), findsOneWidget);
      },
    );

    testWidgets('the button starts a sync and is blocked while one runs', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var syncs = 0;
      await _pumpSheet(tester, onSyncNow: () => syncs++);

      await tester.tap(find.text('Jetzt abgleichen'));
      expect(syncs, 1);

      await _pumpSheet(tester, isSyncing: true, onSyncNow: () => syncs++);
      expect(find.text('Jetzt abgleichen'), findsNothing);
      expect(find.bySemanticsLabel('Abgleich läuft …'), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      expect(syncs, 1);
      handle.dispose();
    });

    testWidgets('the button keeps its text and is blocked when no sync may '
        'start', (tester) async {
      await _pumpSheet(tester, status: SyncStatus.postponed);

      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Jetzt abgleichen'),
            )
            .enabled,
        isFalse,
      );
    });
  });
}

Finder _valueOf(String title, String value) => find.descendant(
  of: find.widgetWithText(ListTile, title),
  matching: find.text(value),
);
