import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/views/entry/shopping_entry_field.dart';
import 'package:app/app/ui_kit/components/inputs/processing_indicator.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

PendingShoppingEntry _pending(String text) =>
    PendingShoppingEntry(id: text, listId: 'list', text: text);

Future<List<String>> _pumpField(
  WidgetTester tester, {
  List<PendingShoppingEntry> pendingEntries = const [],
  String initialText = '',
}) async {
  final submitted = <String>[];
  await pumpView(
    tester,
    Align(
      alignment: Alignment.topCenter,
      child: ShoppingEntryField(
        pendingEntries: pendingEntries,
        placeholder: 'z. B. 2 l Milch',
        onSubmitted: submitted.add,
        initialText: initialText,
      ),
    ),
  );
  return submitted;
}

int _liveRegionCount(String label) => find.semantics
    .byLabel(label)
    .evaluate()
    .where((node) => isSemantics(isLiveRegion: true).matches(node, {}))
    .length;

void main() {
  group('ShoppingEntryField', () {
    testWidgets('a waiting entry shows the turning circle and announces it '
        'until it is processed', (tester) async {
      final handle = tester.ensureSemantics();

      await _pumpField(tester, pendingEntries: [_pending('Milch')]);

      expect(find.byType(ProcessingIndicator), findsOneWidget);
      expect(_liveRegionCount('„Milch“ wird verarbeitet'), 1);

      await _pumpField(tester);

      expect(find.byType(ProcessingIndicator), findsNothing);
      expect(_liveRegionCount('„Milch“ wird verarbeitet'), 0);
      handle.dispose();
    });

    testWidgets('several waiting entries announce the first received', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await _pumpField(
        tester,
        pendingEntries: [_pending('Milch'), _pending('Brot')],
      );

      expect(_liveRegionCount('„Milch“ wird verarbeitet'), 1);
      expect(find.semantics.byLabel('„Brot“ wird verarbeitet'), findsNothing);
      handle.dispose();
    });

    testWidgets('the circle and one announcement stay while the next item is '
        'typed', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpField(tester, pendingEntries: [_pending('Milch')]);

      await tester.enterText(find.byType(TextField), 'Brot');
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ProcessingIndicator), findsOneWidget);
      expect(_liveRegionCount('„Milch“ wird verarbeitet'), 1);
      handle.dispose();
    });

    testWidgets('typed text is cut at 256 UTF-16 units before it is sent', (
      tester,
    ) async {
      final submitted = await _pumpField(tester);

      await tester.enterText(find.byType(TextField), 'a' * 300);
      await tester.pump();
      await tester.tap(find.byIcon(Symbols.arrow_upward_rounded));

      expect(submitted, ['a' * 256]);
    });

    testWidgets('a narrow screen at text scale 2 keeps the text field usable', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpView(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacing.screenMargin,
                ),
                child: ShoppingEntryField(
                  pendingEntries: [_pending('Milch')],
                  placeholder: 'z. B. 2 l Milch',
                  onSubmitted: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(TextField)).width,
        greaterThanOrEqualTo(kMinInteractiveDimension),
      );
    });

    testWidgets('initial text is shown in the field', (tester) async {
      await _pumpField(tester, initialText: '2 Liter Milch');

      expect(find.text('2 Liter Milch'), findsOneWidget);
    });
  });
}
