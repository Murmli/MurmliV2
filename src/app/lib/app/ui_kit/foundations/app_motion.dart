import 'package:material_ui/material_ui.dart';

abstract final class AppMotion {
  static const Curve curve = Easing.standard;
  static const Curve reverseCurve = Easing.standardAccelerate;

  static Duration short(BuildContext context) =>
      _unlessReduced(context, const Duration(milliseconds: 200));

  static Duration medium(BuildContext context) =>
      _unlessReduced(context, const Duration(milliseconds: 300));

  static Duration _unlessReduced(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}
