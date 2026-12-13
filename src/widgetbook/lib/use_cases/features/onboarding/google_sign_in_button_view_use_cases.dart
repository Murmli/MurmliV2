import 'package:app/app/features/onboarding/views/google_sign_in_button_view.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: GoogleSignInButtonView,
  path: '[Features]/Onboarding',
)
Widget defaultGoogleSignInButtonView(BuildContext context) =>
    _googleSignInButton(isSigningIn: false);

@widgetbook.UseCase(
  name: 'Signing in',
  type: GoogleSignInButtonView,
  path: '[Features]/Onboarding',
)
Widget signingInGoogleSignInButtonView(BuildContext context) =>
    _googleSignInButton(isSigningIn: true);

Widget _googleSignInButton({required bool isSigningIn}) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: GoogleSignInButtonView(isSigningIn: isSigningIn, onPressed: () {}),
  ),
);
