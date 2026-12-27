import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

typedef TextSubmission = ({
  bool isSubmitting,
  String? errorText,
  ValueChanged<String> submit,
  VoidCallback clearError,
});

/// Submits one text at a time. [onSubmit] returns the error to show, or `null`
/// once the text is accepted. `isSubmitting` then stays `true`, because the
/// caller leaves the screen.
TextSubmission useTextSubmission(
  Future<String?> Function(String text) onSubmit,
) {
  final context = useContext();
  final isSubmitting = useState(false);
  final errorText = useState<String?>(null);

  Future<void> submit(String text) async {
    if (isSubmitting.value) {
      return;
    }
    isSubmitting.value = true;
    errorText.value = null;
    var isAccepted = false;
    String? error;
    try {
      error = await onSubmit(text);
      isAccepted = error == null;
    } finally {
      if (!isAccepted && context.mounted) {
        isSubmitting.value = false;
        errorText.value = error;
      }
    }
  }

  return (
    isSubmitting: isSubmitting.value,
    errorText: errorText.value,
    submit: (text) => unawaited(submit(text)),
    clearError: () => errorText.value = null,
  );
}
