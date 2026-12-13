import 'package:app/app/ui_kit/components/dialogs/copyable_code.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/pump/pump_component.dart';

const _code = '4bf92f3577b34da6a3ce929d0e0e4736';

List<String> _recordClipboard(WidgetTester tester) {
  final copiedTexts = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedTexts.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copiedTexts;
}

Future<void> _pumpCode(WidgetTester tester, String code) => pumpComponent(
  tester,
  CopyableCode(code: code, copyLabel: 'Kopieren', copiedLabel: 'Kopiert'),
);

void main() {
  group('CopyableCode', () {
    testWidgets('shows the code in groups of eight characters', (tester) async {
      await _pumpCode(tester, _code);

      expect(find.text('4bf92f35 77b34da6 a3ce929d 0e0e4736'), findsOneWidget);
    });

    testWidgets('keeps a shorter last group', (tester) async {
      await _pumpCode(tester, '0123456789');

      expect(find.text('01234567 89'), findsOneWidget);
    });

    testWidgets('copying puts the ungrouped code on the clipboard and '
        'confirms it for a moment', (tester) async {
      final copiedTexts = _recordClipboard(tester);
      await _pumpCode(tester, _code);

      await tester.tap(find.text('Kopieren'));
      await tester.pump();

      expect(copiedTexts, [_code]);
      expect(find.text('Kopiert'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));

      expect(find.text('Kopieren'), findsOneWidget);
    });
  });
}
