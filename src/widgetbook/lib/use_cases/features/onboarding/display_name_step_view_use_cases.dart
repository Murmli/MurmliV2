import 'package:app/app/features/onboarding/views/display_name_step_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/account/sample_display_name.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _StepDemo extends StatefulWidget {
  const _StepDemo({
    this.errorText,
    this.isSubmitting = false,
    this.isOffline = false,
    this.isSignOutOffered = false,
  });

  final String? errorText;
  final bool isSubmitting;
  final bool isOffline;
  final bool isSignOutOffered;

  @override
  State<_StepDemo> createState() => _StepDemoState();
}

class _StepDemoState extends State<_StepDemo> {
  final _controller = TextEditingController(text: sampleDisplayName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DisplayNameStepView(
    controller: _controller,
    maxLength: sampleMaxDisplayNameLength,
    isSubmitting: widget.isSubmitting,
    errorText: widget.errorText,
    onChanged: (_) {},
    onSubmit: widget.isSubmitting ? null : () {},
    onContinueOffline: widget.isOffline ? () {} : null,
    onSignOut: widget.isSignOutOffered ? () {} : null,
  );
}

@widgetbook.UseCase(
  name: 'Default',
  type: DisplayNameStepView,
  path: '[Features]/Onboarding',
)
Widget defaultDisplayNameStepView(BuildContext context) => const _StepDemo();

@widgetbook.UseCase(
  name: 'Submitting',
  type: DisplayNameStepView,
  path: '[Features]/Onboarding',
)
Widget submittingDisplayNameStepView(BuildContext context) =>
    const _StepDemo(isSubmitting: true);

@widgetbook.UseCase(
  name: 'Server unreachable',
  type: DisplayNameStepView,
  path: '[Features]/Onboarding',
)
Widget unreachableDisplayNameStepView(BuildContext context) => _StepDemo(
  errorText: context.t.displayName.errors.unreachable,
  isSignOutOffered: true,
);

@widgetbook.UseCase(
  name: 'Offline',
  type: DisplayNameStepView,
  path: '[Features]/Onboarding',
)
Widget offlineDisplayNameStepView(BuildContext context) =>
    const _StepDemo(isOffline: true);
