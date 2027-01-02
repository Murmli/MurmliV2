import 'package:app/app/ui_kit/components/inputs/pill_input_field.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/input/text_field.dart';
import '../../../../helpers/pump/pump_component.dart';

const _hint = 'Artikel hinzufügen';
const _label = 'Neuer Artikel';
const _sendLabel = 'Senden';
const _attachLabel = 'Anhängen';
const _attachUnavailableHint = 'Kommt bald';

Future<List<String>> _pumpField(
  WidgetTester tester, {
  String? placeholder,
  String? attachLabel,
  VoidCallback? onAttach,
  String? attachUnavailableHint,
  int? maxLength,
  String initialText = '',
  VoidCallback? onLockedTap,
}) async {
  final submitted = <String>[];
  await pumpComponent(
    tester,
    Align(
      alignment: Alignment.topCenter,
      child: PillInputField(
        hint: _hint,
        label: _label,
        sendLabel: _sendLabel,
        onSubmitted: submitted.add,
        placeholder: placeholder,
        attachLabel: attachLabel,
        onAttach: onAttach,
        attachUnavailableHint: attachUnavailableHint,
        maxLength: maxLength,
        initialText: initialText,
        onLockedTap: onLockedTap,
      ),
    ),
  );
  return submitted;
}

bool _hasFocus(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

Future<void> _tapSend(WidgetTester tester) async {
  await tester.tap(find.byIcon(Symbols.arrow_upward_rounded));
  await tester.pump();
}

void main() {
  group('PillInputField', () {
    group('sending', () {
      testWidgets('empty field disables send and a tap sends nothing', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final submitted = await _pumpField(tester);

        expect(
          tester.getSemantics(find.bySemanticsLabel(_sendLabel)),
          isSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
        );
        await _tapSend(tester);

        expect(submitted, isEmpty);
        handle.dispose();
      });

      testWidgets(
        'spaces only disable send and neither the send button nor the send key send',
        (tester) async {
          final handle = tester.ensureSemantics();
          final submitted = await _pumpField(tester);

          await enterFieldText(tester, '   ');

          expect(
            tester.getSemantics(find.bySemanticsLabel(_sendLabel)),
            isSemantics(hasEnabledState: true, isEnabled: false),
          );
          await _tapSend(tester);
          await tester.testTextInput.receiveAction(TextInputAction.send);
          await tester.pump();

          expect(submitted, isEmpty);
          expect(fieldText(tester), '   ');
          handle.dispose();
        },
      );

      testWidgets(
        'send hands over the untrimmed text, clears and keeps focus',
        (tester) async {
          final submitted = await _pumpField(tester);

          await enterFieldText(tester, '  Milch ');
          await _tapSend(tester);

          expect(submitted, ['  Milch ']);
          expect(fieldText(tester), isEmpty);
          expect(_hasFocus(tester), isTrue);
        },
      );

      testWidgets('send key hands over the text, clears and keeps focus', (
        tester,
      ) async {
        final submitted = await _pumpField(tester);

        await enterFieldText(tester, 'Brot');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();

        expect(submitted, ['Brot']);
        expect(fieldText(tester), isEmpty);
        expect(_hasFocus(tester), isTrue);
      });

      testWidgets(
        'typed text enables send and carries the field label as hint',
        (tester) async {
          final handle = tester.ensureSemantics();
          await _pumpField(tester);

          await enterFieldText(tester, 'Milch');

          expect(
            tester.getSemantics(find.bySemanticsLabel(_sendLabel)),
            isSemantics(
              isButton: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
              hint: _label,
            ),
          );
          handle.dispose();
        },
      );

      testWidgets('initial text is shown and enables send', (tester) async {
        final submitted = await _pumpField(tester, initialText: 'Milch');

        expect(fieldText(tester), 'Milch');
        await _tapSend(tester);

        expect(submitted, ['Milch']);
      });
    });

    group('locked', () {
      testWidgets('a tap calls the callback without focus or keyboard', (
        tester,
      ) async {
        var lockedTaps = 0;
        await _pumpField(tester, onLockedTap: () => lockedTaps++);

        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();

        expect(lockedTaps, 2);
        expect(_hasFocus(tester), isFalse);
        expect(tester.testTextInput.isVisible, isFalse);
      });

      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        testWidgets(
          'the screen reader keeps the label and its tap calls the callback '
          'on ${platform.name}',
          (tester) async {
            final handle = tester.ensureSemantics();
            var lockedTaps = 0;
            await _pumpField(tester, onLockedTap: () => lockedTaps++);
            final field = find.semantics.byLabel('$_label\n$_hint');

            expect(
              field,
              isSemantics(
                isTextField: true,
                isReadOnly: true,
                hasTapAction: true,
                hasFocusAction: false,
              ),
            );
            tester.semantics.tap(field);
            await tester.pumpAndSettle();

            expect(lockedTaps, 1);
            expect(_hasFocus(tester), isFalse);
            handle.dispose();
          },
          variant: TargetPlatformVariant.only(platform),
        );
      }

      testWidgets(
        'moving the focus across it with the keyboard calls nothing',
        (tester) async {
          var lockedTaps = 0;
          await pumpComponent(
            tester,
            Column(
              children: [
                TextButton(onPressed: () {}, child: const Text('before')),
                PillInputField(
                  hint: _hint,
                  label: _label,
                  sendLabel: _sendLabel,
                  onSubmitted: (_) {},
                  onLockedTap: () => lockedTaps++,
                ),
                TextButton(onPressed: () {}, child: const Text('after')),
              ],
            ),
          );
          bool isFocused(String label) =>
              Focus.of(tester.element(find.text(label))).hasPrimaryFocus;

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(isFocused('before'), isTrue);
          for (var step = 0; step < 3 && !isFocused('after'); step++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
          }

          expect(isFocused('after'), isTrue);
          expect(lockedTaps, 0);
          expect(tester.testTextInput.isVisible, isFalse);
        },
      );

      testWidgets('locking it while typing closes the keyboard and keeps the '
          'text, also when sending', (tester) async {
        var lockedTaps = 0;
        await _pumpField(tester);
        await enterFieldText(tester, 'Milch');
        expect(tester.testTextInput.isVisible, isTrue);

        final submitted = await _pumpField(
          tester,
          onLockedTap: () => lockedTaps++,
        );
        await tester.pumpAndSettle();

        expect(_hasFocus(tester), isFalse);
        expect(tester.testTextInput.isVisible, isFalse);

        await _tapSend(tester);

        expect(lockedTaps, 1);
        expect(submitted, isEmpty);
        expect(fieldText(tester), 'Milch');
      });

      testWidgets('unlocking it sends the kept text', (tester) async {
        await _pumpField(tester, initialText: 'Milch', onLockedTap: () {});

        final submitted = await _pumpField(tester);
        await _tapSend(tester);

        expect(submitted, ['Milch']);
        expect(fieldText(tester), isEmpty);
      });
    });

    group('attach button', () {
      testWidgets('without an attach label there is no attach button', (
        tester,
      ) async {
        await _pumpField(tester);

        expect(find.byIcon(Symbols.attach_file_rounded), findsNothing);
      });

      testWidgets('without onAttach it is disabled and a tap does nothing', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final submitted = await _pumpField(tester, attachLabel: _attachLabel);

        expect(
          tester.getSemantics(find.bySemanticsLabel(_attachLabel)),
          isSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
        );
        await tester.tap(find.byIcon(Symbols.attach_file_rounded));
        await tester.pump();

        expect(submitted, isEmpty);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });

      testWidgets('without onAttach a tap shows the unavailable hint, which '
          'the screen reader reads as the hint of the button', (tester) async {
        final handle = tester.ensureSemantics();
        await _pumpField(
          tester,
          attachLabel: _attachLabel,
          attachUnavailableHint: _attachUnavailableHint,
        );

        expect(
          tester.getSemantics(find.bySemanticsLabel(_attachLabel)),
          isSemantics(hint: _attachUnavailableHint, isEnabled: false),
        );
        expect(find.text(_attachUnavailableHint), findsNothing);

        await tester.tap(find.byIcon(Symbols.attach_file_rounded));
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text(_attachUnavailableHint), findsOneWidget);
        handle.dispose();
      });

      testWidgets('with onAttach a tap calls it and shows no unavailable '
          'hint', (tester) async {
        var attached = 0;
        await _pumpField(
          tester,
          attachLabel: _attachLabel,
          onAttach: () => attached++,
          attachUnavailableHint: _attachUnavailableHint,
        );

        await tester.tap(find.byIcon(Symbols.attach_file_rounded));
        await tester.pump(const Duration(milliseconds: 500));

        expect(attached, 1);
        expect(find.text(_attachUnavailableHint), findsNothing);
      });
    });

    group('input filtering', () {
      testWidgets('windows line breaks become one space', (tester) async {
        await _pumpField(tester);

        await enterFieldText(tester, 'Milch\r\nBrot');

        expect(fieldText(tester), 'Milch Brot');
      });

      testWidgets('300 letters are cut silently at 256', (tester) async {
        await _pumpField(tester, maxLength: 256);

        await enterFieldText(tester, 'a' * 300);

        expect(fieldText(tester), 'a' * 256);
      });

      testWidgets('300 emoji are cut at 256 UTF-16 units', (tester) async {
        await _pumpField(tester, maxLength: 256);

        await enterFieldText(tester, '😀' * 300);

        final text = fieldText(tester);
        expect(text.length, 256);
        expect(text.codeUnitAt(255), inInclusiveRange(0xDC00, 0xDFFF));
      });

      testWidgets('a cut inside a surrogate pair drops the high surrogate', (
        tester,
      ) async {
        await _pumpField(tester, maxLength: 256);

        await enterFieldText(tester, 'a${'😀' * 300}');

        final text = fieldText(tester);
        expect(text.length, 255);
        expect(text.codeUnitAt(254), inInclusiveRange(0xDC00, 0xDFFF));
      });

      testWidgets('without maxLength the text is not cut', (tester) async {
        await _pumpField(tester);

        await enterFieldText(tester, 'a' * 300);

        expect(fieldText(tester), hasLength(300));
      });

      testWidgets(
        'a line break pasted at the limit is replaced before cutting',
        (tester) async {
          await _pumpField(tester, maxLength: 5);

          await enterFieldText(tester, 'ab\r\ncdef');

          expect(fieldText(tester), 'ab cd');
        },
      );
    });

    testWidgets('text field label is read together with the placeholder', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpField(tester);

      expect(
        tester.getSemantics(find.byType(TextField)),
        isSemantics(isTextField: true, label: '$_label\n$_hint'),
      );
      handle.dispose();
    });

    testWidgets('a placeholder replaces the visible hint while the text field '
        'label is still read together with the hint', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpField(tester, placeholder: 'z. B. 2 l Milch');

      expect(find.text('z. B. 2 l Milch'), findsOneWidget);
      expect(find.text(_hint), findsNothing);
      expect(
        tester.getSemantics(find.byType(TextField)),
        isSemantics(isTextField: true, label: '$_label\n$_hint'),
      );
      handle.dispose();
    });

    testWidgets('the placeholder is centered vertically in the field', (
      tester,
    ) async {
      await _pumpField(tester, placeholder: 'z. B. 2 l Milch');

      expect(
        tester.getCenter(find.text('z. B. 2 l Milch')).dy,
        moreOrLessEquals(
          tester.getCenter(find.byType(PillInputField)).dy,
          epsilon: 1,
        ),
      );
    });
  });
}
