import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpView(
  WidgetTester tester,
  Widget view, {
  TextDirection textDirection = TextDirection.ltr,
}) => tester.pumpWidget(
  TranslationProvider(
    child: MaterialApp(
      theme: AppTheme.light,
      home: Directionality(
        textDirection: textDirection,
        child: Scaffold(body: view),
      ),
    ),
  ),
);
