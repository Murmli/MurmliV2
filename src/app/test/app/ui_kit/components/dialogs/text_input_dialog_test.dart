import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/pump/pump_dialog_host.dart';

const _confirm = 'Anlegen';
const _cancel = 'Abbrechen';

Future<List<String>> _pumpDialog(
  WidgetTester tester, {
  String initialText = '',
  int maxLength = 100,
  VoidCallback? onCancel,
}) async {
  final submitted = <String>[];
  await pumpComponent(
    tester,
    TextInputDialog(
      title: 'Neue Liste',
      label: 'Name der Liste',
      confirmLabel: _confirm,
      cancelLabel: _cancel,
      initialText: initialText,
      maxLength: maxLength,
      onSubmit: submitted.add,
      onCancel: onCancel ?? () {},
    ),
  );
  return submitted;
}

FilledButton _confirmButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton));

Future<void> _enterText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

Future<Future<String?>> _openDialog(
  WidgetTester tester, {
  String initialText = '',
}) async {
  final result = showTextInputDialog(
    await pumpDialogHost(tester),
    title: 'Neue Liste',
    label: 'Name der Liste',
    confirmLabel: _confirm,
    cancelLabel: _cancel,
    initialText: initialText,
    maxLength: 100,
  );
  await tester.pumpAndSettle();
  return result;
}

void main() {
  group('TextInputDialog', () {
    testWidgets('an empty field disables the confirm action', (tester) async {
      await _pumpDialog(tester);

      expect(_confirmButton(tester).onPressed, isNull);
    });

    testWidgets('only spaces keep the confirm action disabled', (tester) async {
      await _pumpDialog(tester);

      await _enterText(tester, '   ');

      expect(_confirmButton(tester).onPressed, isNull);
    });

    testWidgets('the done key submits nothing for only spaces', (tester) async {
      final submitted = await _pumpDialog(tester);
      await _enterText(tester, '   ');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(submitted, isEmpty);
    });

    testWidgets('the done key submits the trimmed text', (tester) async {
      final submitted = await _pumpDialog(tester);
      await _enterText(tester, '  Grillabend ');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(submitted, ['Grillabend']);
    });

    testWidgets('confirming reports the trimmed text once', (tester) async {
      final submitted = await _pumpDialog(tester);
      await _enterText(tester, '  Wocheneinkauf  ');

      await tester.tap(find.text(_confirm));
      await tester.tap(find.text(_confirm));
      await tester.pump();

      expect(submitted, ['Wocheneinkauf']);
    });

    testWidgets('after the first submit the confirm action is disabled', (
      tester,
    ) async {
      await _pumpDialog(tester);
      await _enterText(tester, 'Wocheneinkauf');

      await tester.tap(find.text(_confirm));
      await tester.pump();

      expect(_confirmButton(tester).onPressed, isNull);
    });

    testWidgets('150 letters are cut to the limit of 100', (tester) async {
      await _pumpDialog(tester);

      await _enterText(tester, 'a' * 150);

      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'a' * 100,
      );
    });

    testWidgets('a prefilled name is selected as a whole', (tester) async {
      await _pumpDialog(tester, initialText: 'Grillabend');

      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;

      expect(controller.text, 'Grillabend');
      expect(
        controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 10),
      );
    });

    testWidgets('a prefilled name has focus and keeps confirm disabled', (
      tester,
    ) async {
      await _pumpDialog(tester, initialText: 'Grillabend');
      await tester.pump();

      expect(_confirmButton(tester).onPressed, isNull);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
    });

    testWidgets('a changed name enables the confirm action', (tester) async {
      await _pumpDialog(tester, initialText: 'Grillabend');

      await _enterText(tester, 'Wocheneinkauf');

      expect(_confirmButton(tester).onPressed, isNotNull);
    });

    testWidgets(
      'a name that differs from the prefill only in spaces keeps confirm disabled',
      (tester) async {
        await _pumpDialog(tester, initialText: 'Grillabend');

        await _enterText(tester, '  Grillabend ');

        expect(_confirmButton(tester).onPressed, isNull);
      },
    );

    testWidgets('the done key submits nothing for an unchanged name', (
      tester,
    ) async {
      final submitted = await _pumpDialog(tester, initialText: 'Grillabend');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(submitted, isEmpty);
    });

    testWidgets('the hint is shown below the field when given', (tester) async {
      await pumpComponent(
        tester,
        TextInputDialog(
          title: 'Neue Liste',
          label: 'Name der Liste',
          hint: 'Den Namen kannst du später ändern.',
          confirmLabel: _confirm,
          cancelLabel: _cancel,
          maxLength: 100,
          onSubmit: (_) {},
          onCancel: () {},
        ),
      );

      expect(find.text('Den Namen kannst du später ändern.'), findsOneWidget);
    });

    testWidgets('cancelling calls onCancel', (tester) async {
      var cancelled = 0;
      await _pumpDialog(tester, onCancel: () => cancelled++);

      await tester.tap(find.text(_cancel));

      expect(cancelled, 1);
    });
  });

  group('showTextInputDialog', () {
    testWidgets('confirming returns the trimmed text', (tester) async {
      final result = await _openDialog(tester);
      await _enterText(tester, '  Wocheneinkauf  ');

      await tester.tap(find.text(_confirm));
      await tester.pumpAndSettle();

      expect(await result, 'Wocheneinkauf');
      expect(find.byType(TextInputDialog), findsNothing);
    });

    testWidgets('cancelling returns null', (tester) async {
      final result = await _openDialog(tester, initialText: 'Grillabend');

      await tester.tap(find.text(_cancel));
      await tester.pumpAndSettle();

      expect(await result, isNull);
    });

    testWidgets('tapping outside the dialog returns null', (tester) async {
      final result = await _openDialog(tester, initialText: 'Grillabend');

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isNull);
    });

    testWidgets('submit and cancel in one frame close only the dialog', (
      tester,
    ) async {
      final result = await _openDialog(tester, initialText: 'Grillabend');
      final dialog = tester.widget<TextInputDialog>(
        find.byType(TextInputDialog),
      );

      dialog.onSubmit('Grillabend');
      dialog.onCancel();
      await tester.pumpAndSettle();

      expect(await result, 'Grillabend');
      expect(find.byType(Scaffold), findsOneWidget);
    });

    testWidgets('cancel and submit in one frame close only the dialog', (
      tester,
    ) async {
      final result = await _openDialog(tester, initialText: 'Grillabend');
      final dialog = tester.widget<TextInputDialog>(
        find.byType(TextInputDialog),
      );

      dialog.onCancel();
      dialog.onSubmit('Grillabend');
      await tester.pumpAndSettle();

      expect(await result, isNull);
      expect(find.byType(Scaffold), findsOneWidget);
    });
  });
}
