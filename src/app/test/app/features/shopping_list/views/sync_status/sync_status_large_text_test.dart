import 'dart:async';

import 'package:app/app/core/time/relative_time_label.dart';
import 'package:app/app/features/credits/views/credit_balance_button.dart';
import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_view.dart';
import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_typography.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';
import '../../../credits/credits_test_setup.dart';

void main() {
  setUpAll(() async {
    // The glyphs of the test font are far wider than those of the app.
    await (FontLoader(
      AppTypography.bodyFontFamily,
    )..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'))).load();
    for (final locale in AppLocale.values) {
      await locale.build();
      await initializeDateFormatting(locale.languageCode);
    }
  });

  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

  void useSmallScreen(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  void useSmallScreenWithLargeText(WidgetTester tester) {
    useSmallScreen(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  bool isCut(WidgetTester tester, Finder text) => tester
      .renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      )
      .didExceedMaxLines;

  Future<void> pumpLine(
    WidgetTester tester,
    SyncStatus status, {
    required int itemCount,
    VoidCallback? onTap,
    Widget? trailing,
  }) => pumpView(
    tester,
    Align(
      alignment: AlignmentDirectional.topStart,
      child: SyncStatusLine(
        status: status,
        waitingChangeCount: 12,
        checkedCount: itemCount,
        totalCount: itemCount,
        onTap: onTap ?? () {},
        trailing: trailing,
      ),
    ),
  );

  for (final locale in AppLocale.values) {
    testWidgets('on a screen of 320 x 568 at text scale 2 every status line in '
        '${locale.languageCode} is complete', (tester) async {
      LocaleSettings.setLocaleSync(locale);
      useSmallScreenWithLargeText(tester);

      for (final status in SyncStatus.values) {
        await pumpLine(tester, status, itemCount: 20);

        expect(tester.takeException(), isNull, reason: status.name);
        expect(isCut(tester, find.byType(Text)), isFalse, reason: status.name);
      }
    });

    testWidgets('on a screen of 320 x 568 at text scale 2 every status line in '
        '${locale.languageCode} is complete next to four digits of credits, '
        'and both targets take their taps', (tester) async {
      LocaleSettings.setLocaleSync(locale);
      useSmallScreenWithLargeText(tester);

      for (final status in SyncStatus.values) {
        final taps = <String>[];
        await pumpLine(
          tester,
          status,
          itemCount: 20,
          onTap: () => taps.add('sync'),
          trailing: CreditBalanceButton(
            state: availableCredits(balance: 1234),
            onTap: () => taps.add('credits'),
          ),
        );

        expect(tester.takeException(), isNull, reason: status.name);
        for (final text in find.byType(Text).evaluate()) {
          expect(
            isCut(tester, find.byWidget(text.widget)),
            isFalse,
            reason: status.name,
          );
        }
        final line = tester.getRect(find.byType(SyncStatusLine));
        final credits = tester.getRect(find.byType(CreditBalanceButton));
        expect(credits.right, line.right - AppSpacing.screenMargin);
        for (final position in [
          line.topLeft + const Offset(AppSpacing.screenMargin + 1, 1),
          Offset(credits.left - 1, line.bottom - 1),
          Offset(credits.left + 1, line.top + 1),
          Offset(credits.right - 1, line.bottom - 1),
        ]) {
          await tester.tapAt(position);
        }
        expect(taps, [
          'sync',
          'sync',
          'credits',
          'credits',
        ], reason: status.name);
      }
    });

    testWidgets('on a screen of 320 x 568 at text scale 2 every sheet in '
        '${locale.languageCode} is complete and its button reachable', (
      tester,
    ) async {
      LocaleSettings.setLocaleSync(locale);
      useSmallScreenWithLargeText(tester);

      for (final status in SyncStatus.values) {
        await pumpView(tester, SizedBox(key: ValueKey(status)));
        unawaited(
          showAppBottomSheet<void>(
            tester.element(find.byType(Scaffold)),
            builder: (_, _) => SyncStatusView(
              status: status,
              waitingChangeCount: 1000,
              lastSyncedAtLabel: relativeTimeLabel(
                locale.buildSync(),
                DateTime(2026, 12, 24, 22, 55),
                now: DateTime(2026, 12, 29),
              ),
              isSyncing: false,
              onSyncNow: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: status.name);
        final texts = find.descendant(
          of: find.byType(SyncStatusView),
          matching: find.byType(Text),
        );
        expect(texts, findsNWidgets(8));
        for (final text in texts.evaluate()) {
          expect(
            isCut(tester, find.byWidget(text.widget)),
            isFalse,
            reason: (text.widget as Text).data,
          );
        }
        await tester.ensureVisible(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(find.byType(FilledButton).hitTestable(), findsOneWidget);

        Navigator.of(tester.element(find.byType(SyncStatusView))).pop();
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('a text on two lines keeps a gap to the edges of the line', (
    tester,
  ) async {
    useSmallScreenWithLargeText(tester);
    await pumpLine(tester, SyncStatus.failing, itemCount: 20);

    final line = tester.getRect(find.byType(SyncStatusLine));
    final text = tester.getRect(find.byType(Text));
    expect(text.height, greaterThan(kMinInteractiveDimension));
    expect(text.top - line.top, AppSpacing.space8);
    expect(line.bottom - text.bottom, AppSpacing.space8);
  });

  testWidgets('at the normal text size a longer text is cut after two lines, '
      'the credits next to it are complete', (tester) async {
    useSmallScreen(tester);
    final button = CreditBalanceButton(
      state: availableCredits(balance: 1234),
      onTap: () {},
    );
    await pumpView(tester, Center(child: button));
    final creditsWidth = tester.getSize(find.text('1.234')).width;

    await pumpLine(
      tester,
      SyncStatus.failing,
      itemCount: 10000000000000,
      trailing: button,
    );

    expect(tester.takeException(), isNull);
    final credits = find.text('1.234');
    final details = find.byWidgetPredicate(
      (widget) => widget is Text && widget.textSpan != null,
    );
    expect(isCut(tester, details), isTrue);
    expect(tester.getSize(details).height, 2 * tester.getSize(credits).height);
    expect(isCut(tester, credits), isFalse);
    expect(tester.getSize(credits).width, creditsWidth);
  });
}
