import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

Future<void> _pumpLine(
  WidgetTester tester,
  SyncStatus status, {
  int waitingChangeCount = 0,
  int checkedCount = 0,
  int totalCount = 0,
  VoidCallback? onTap,
}) => pumpView(
  tester,
  Align(
    alignment: AlignmentDirectional.topStart,
    child: SyncStatusLine(
      status: status,
      waitingChangeCount: waitingChangeCount,
      checkedCount: checkedCount,
      totalCount: totalCount,
      onTap: onTap ?? () {},
    ),
  ),
);

RenderParagraph _paragraph(WidgetTester tester) => tester.renderObject(
  find.descendant(
    of: find.byType(SyncStatusLine),
    matching: find.byWidgetPredicate(
      (widget) => widget is RichText && widget.text.toPlainText().length > 1,
    ),
  ),
);

Map<String, Color?> _textColors(WidgetTester tester) {
  final colors = <String, Color?>{};
  void collect(InlineSpan span, TextStyle? inherited) {
    if (span is TextSpan) {
      final style = inherited?.merge(span.style) ?? span.style;
      if (span.text case final text?) {
        colors[text] = style?.color;
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        collect(child, style);
      }
    }
  }

  collect(_paragraph(tester).text, null);
  return colors;
}

void main() {
  group('SyncStatusLine', () {
    for (final (status, symbol, waitingCount, text, textWithoutItems) in const [
      (
        SyncStatus.synced,
        Symbols.cloud_done_rounded,
        0,
        '3 von 20 erledigt',
        'Alles abgeglichen',
      ),
      (
        SyncStatus.syncing,
        Symbols.cloud_sync_rounded,
        0,
        '3 von 20 erledigt',
        'Gleicht gerade ab',
      ),
      (
        SyncStatus.waiting,
        Symbols.cloud_upload_rounded,
        2,
        '2 warten · 3 von 20 erledigt',
        '2 warten',
      ),
      (
        SyncStatus.waiting,
        Symbols.cloud_upload_rounded,
        1,
        '1 wartet · 3 von 20 erledigt',
        '1 wartet',
      ),
      (
        SyncStatus.offline,
        Symbols.cloud_off_rounded,
        2,
        'Offline · 3 von 20 erledigt',
        'Offline',
      ),
      (
        SyncStatus.failing,
        Symbols.cloud_alert_rounded,
        2,
        'Nicht abgeglichen · 3 von 20 erledigt',
        'Nicht abgeglichen',
      ),
      (
        SyncStatus.postponed,
        Symbols.cloud_alert_rounded,
        2,
        'Nicht abgeglichen · 3 von 20 erledigt',
        'Nicht abgeglichen',
      ),
    ]) {
      testWidgets('${status.name} with $waitingCount waiting changes shows its '
          'symbol and "$text", without items "$textWithoutItems"', (
        tester,
      ) async {
        await _pumpLine(
          tester,
          status,
          waitingChangeCount: waitingCount,
          checkedCount: 3,
          totalCount: 20,
        );
        expect(find.text(text), findsOneWidget);
        expect(find.byIcon(symbol), findsOneWidget);

        await _pumpLine(tester, status, waitingChangeCount: waitingCount);
        expect(find.text(textWithoutItems), findsOneWidget);
        expect(find.byIcon(symbol), findsOneWidget);
      });
    }

    testWidgets('only the symbol of a status that needs attention stands out', (
      tester,
    ) async {
      for (final (status, color) in [
        (SyncStatus.synced, AppColors.light.inkTertiary),
        (SyncStatus.syncing, AppColors.light.inkTertiary),
        (SyncStatus.waiting, AppColors.light.primaryText),
        (SyncStatus.offline, AppColors.light.primaryText),
        (SyncStatus.failing, AppColors.light.primaryText),
        (SyncStatus.postponed, AppColors.light.primaryText),
      ]) {
        await _pumpLine(tester, status, waitingChangeCount: 1);

        expect(
          tester.widget<Icon>(find.byType(Icon)).color,
          color,
          reason: status.name,
        );
      }
    });

    testWidgets('only the counter turns green once every item is checked', (
      tester,
    ) async {
      await _pumpLine(
        tester,
        SyncStatus.offline,
        checkedCount: 19,
        totalCount: 20,
      );
      expect(_textColors(tester), {
        'Offline · ': AppColors.light.inkSecondary,
        '19 von 20 erledigt': AppColors.light.inkSecondary,
      });

      await _pumpLine(
        tester,
        SyncStatus.offline,
        checkedCount: 20,
        totalCount: 20,
      );
      await tester.pumpAndSettle();

      expect(_textColors(tester), {
        'Offline · ': AppColors.light.inkSecondary,
        '20 von 20 erledigt': AppColors.light.onTarget,
      });
    });

    testWidgets('the first item of an empty list shows no green counter', (
      tester,
    ) async {
      await _pumpLine(tester, SyncStatus.synced);

      await _pumpLine(tester, SyncStatus.synced, totalCount: 1);

      expect(_textColors(tester), {
        '0 von 1 erledigt': AppColors.light.inkSecondary,
      });
    });

    for (final (status, waitingCount, label, labelWithoutItems) in const [
      (
        SyncStatus.synced,
        0,
        'Alles abgeglichen, 3 von 20 erledigt',
        'Alles abgeglichen',
      ),
      (
        SyncStatus.syncing,
        0,
        'Gleicht gerade ab, 3 von 20 erledigt',
        'Gleicht gerade ab',
      ),
      (
        SyncStatus.waiting,
        2,
        '2 Änderungen warten, 3 von 20 erledigt',
        '2 Änderungen warten',
      ),
      (
        SyncStatus.waiting,
        1,
        '1 Änderung wartet, 3 von 20 erledigt',
        '1 Änderung wartet',
      ),
      (SyncStatus.offline, 0, 'Offline, 3 von 20 erledigt', 'Offline'),
      (
        SyncStatus.failing,
        0,
        'Nicht abgeglichen, 3 von 20 erledigt',
        'Nicht abgeglichen',
      ),
      (
        SyncStatus.postponed,
        0,
        'Nicht abgeglichen, 3 von 20 erledigt',
        'Nicht abgeglichen',
      ),
    ]) {
      testWidgets('screen readers hear "$label" as one button, without items '
          '"$labelWithoutItems"', (tester) async {
        final handle = tester.ensureSemantics();
        var taps = 0;
        await _pumpLine(
          tester,
          status,
          waitingChangeCount: waitingCount,
          checkedCount: 3,
          totalCount: 20,
          onTap: () => taps++,
        );

        final node = find.semantics.byLabel(label);
        expect(
          node,
          isSemantics(
            label: label,
            hint: 'Details zum Abgleich anzeigen',
            isButton: true,
            hasTapAction: true,
          ),
        );
        expect(find.semantics.byLabel(RegExp('erledigt')), findsOneWidget);
        tester.semantics.tap(node);
        expect(taps, 1);

        await _pumpLine(tester, status, waitingChangeCount: waitingCount);
        expect(find.semantics.byLabel(labelWithoutItems), findsOneWidget);
        handle.dispose();
      });
    }

    testWidgets('it starts at the screen margin and takes taps on its whole '
        'width and height', (tester) async {
      final taps = <Offset>[];
      await _pumpLine(
        tester,
        SyncStatus.synced,
        checkedCount: 3,
        totalCount: 20,
        onTap: () => taps.add(Offset.zero),
      );
      final line = tester.getRect(find.byType(SyncStatusLine));

      expect(line.height, kMinInteractiveDimension);
      expect(
        tester.getTopLeft(find.byType(Icon)).dx - line.left,
        AppSpacing.screenMargin,
      );
      for (final position in [
        line.topLeft + const Offset(AppSpacing.screenMargin + 1, 1),
        line.bottomRight - const Offset(AppSpacing.screenMargin + 1, 1),
      ]) {
        await tester.tapAt(position);
      }
      expect(taps, hasLength(2));
    });

    testWidgets('the English line counts one and several waiting changes', (
      tester,
    ) async {
      await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.en));
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

      await _pumpLine(tester, SyncStatus.waiting, waitingChangeCount: 1);
      expect(find.text('1 waiting'), findsOneWidget);

      await _pumpLine(
        tester,
        SyncStatus.waiting,
        waitingChangeCount: 2,
        checkedCount: 3,
        totalCount: 20,
      );
      expect(find.text('2 waiting · 3 of 20 done'), findsOneWidget);
    });
  });
}
