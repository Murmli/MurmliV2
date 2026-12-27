import 'dart:async';

import 'package:app/app/ui_kit/components/dialogs/async_text_input_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_dialog_host.dart';

const _confirm = 'Speichern';
const _cancel = 'Abbrechen';
const _error = 'Der Name ist zu lang.';

class _Submissions {
  final texts = <String>[];
  var _answer = Completer<String?>();

  Future<String?> submit(String text) {
    texts.add(text);
    return _answer.future;
  }

  void answer(String? errorText) {
    _answer.complete(errorText);
    _answer = Completer();
  }
}

Future<_Submissions> _openDialog(WidgetTester tester) async {
  final submissions = _Submissions();
  unawaited(
    showAsyncTextInputDialog(
      await pumpDialogHost(tester),
      title: 'Name ändern',
      label: 'Dein Name',
      confirmLabel: _confirm,
      cancelLabel: _cancel,
      initialText: 'Anna',
      maxLength: 40,
      onSubmit: submissions.submit,
    ),
  );
  await tester.pumpAndSettle();
  return submissions;
}

Future<void> _submitText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byType(FilledButton));
  await tester.pump();
}

bool _isConfirmEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

void main() {
  group('AsyncTextInputDialog', () {
    testWidgets('an unchanged text cannot be submitted', (tester) async {
      await _openDialog(tester);

      expect(_isConfirmEnabled(tester), isFalse);
    });

    testWidgets('an accepted text closes the dialog', (tester) async {
      final submissions = await _openDialog(tester);
      await _submitText(tester, ' Bea ');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      submissions.answer(null);
      await tester.pumpAndSettle();

      expect(submissions.texts, ['Bea']);
      expect(find.byType(AsyncTextInputDialog), findsNothing);
    });

    testWidgets('two quick submits run once', (tester) async {
      final submissions = await _openDialog(tester);
      await tester.enterText(find.byType(TextField), 'Bea');
      await tester.pump();

      await tester.tap(find.byType(FilledButton));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submissions.texts, ['Bea']);
      expect(_isConfirmEnabled(tester), isFalse);
      submissions.answer(null);
      await tester.pumpAndSettle();
    });

    testWidgets('the text cannot be edited while its submission runs', (
      tester,
    ) async {
      bool isReadOnly() =>
          tester.widget<TextField>(find.byType(TextField)).readOnly;
      final submissions = await _openDialog(tester);
      expect(isReadOnly(), isFalse);

      await _submitText(tester, 'Bea');
      expect(isReadOnly(), isTrue);

      submissions.answer(_error);
      await tester.pumpAndSettle();
      expect(isReadOnly(), isFalse);
    });

    testWidgets('an error keeps the dialog open with the text until it is '
        'edited, then the text can be submitted again', (tester) async {
      final submissions = await _openDialog(tester);
      await _submitText(tester, 'Bea');

      submissions.answer(_error);
      await tester.pumpAndSettle();
      expect(find.text(_error), findsOneWidget);
      expect(find.text('Bea'), findsOneWidget);
      expect(_isConfirmEnabled(tester), isTrue);

      await tester.enterText(find.byType(TextField), 'Cleo');
      await tester.pump();
      expect(find.text(_error), findsNothing);

      await tester.tap(find.byType(FilledButton));
      submissions.answer(null);
      await tester.pumpAndSettle();
      expect(submissions.texts, ['Bea', 'Cleo']);
      expect(find.byType(AsyncTextInputDialog), findsNothing);
    });

    testWidgets('an answer after cancelling closes nothing else', (
      tester,
    ) async {
      final submissions = await _openDialog(tester);
      await _submitText(tester, 'Bea');
      await tester.tap(find.text(_cancel));
      await tester.pumpAndSettle();
      expect(find.byType(AsyncTextInputDialog), findsNothing);

      submissions.answer(null);
      await tester.pumpAndSettle();

      expect(find.byType(Scaffold), findsOneWidget);
    });
  });
}
