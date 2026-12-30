---
name: flutter-conventions
description: Bei Flutter/Dart-Entwicklung nutzen – Widgets, State, Tests, pub. Enthält die Flutter-Konventionen dieses Projekts.
---

# Flutter-Konventionen

Kurzfassung der offiziellen Flutter-AI-Rules, an dieses Projekt angepasst:

- Null-safe; `!` nur, wenn Nicht-Null garantiert ist
- Kleine, komponierte Widgets: private Widget-Klassen statt Helper-Methoden,
  `const`-Konstruktoren wo möglich, keine teure Arbeit in `build()`,
  `ListView.builder` für lange Listen
- State: Riverpod (`hooks_riverpod`, Provider per `riverpod_generator`);
  weitere State-Pakete nur auf explizite Anforderung
- Routing: auto_route (Routen per `auto_route_generator`), nie go_router;
  Dialoge und Sheets nur über die `show…`-Funktionen des Baukastens
- `package:flutter_lints` in `analysis_options.yaml`; Tests mit
  `flutter_test`/`package:test`, Fakes vor Mocks
- Vollständige Rules: https://github.com/flutter/flutter/blob/main/docs/rules/rules.md

## Projekt-Konventionen

- Styling kommt aus dem Theme (`lib/app/ui_kit/foundations/app_theme.dart`, jedes Component-Theme hat eine eigene Datei unter `lib/app/ui_kit/foundations/themes/`): Widgets nutzen Material-Widgets ohne Instanz-Styles (`FilledButton`, `OutlinedButton`, `ListTile`, `Chip`, `Divider`) und Textrollen über `TextTheme.of(context)`. Fehlt etwas, wird das Component-Theme erweitert, nicht das Widget gestylt. Ausnahme: Anmelde-Buttons von Anbietern (Apple, Google) folgen der Design-Vorgabe des Anbieters und dürfen sich selbst stylen.
- Konstanten nur für Layout und Custom-Elemente: Abstände aus `AppSpacing` (4px-Raster), Animationsdauern aus `AppMotion` (bei reduzierter Bewegung `Duration.zero`); `AppTypography` und `AppRadius` direkt nur in selbst gezeichneten Elementen (Navigationsleiste, `BrandMark`, `IconTile`, `CardGroup`). Komponentenmaße bleiben lokal im Widget.
- Feature-Ordner (`lib/app/features/<feature>/`): Seiten flach, Modelle in `models/`, Riverpod-Provider in `providers/`, Widgets in `widgets/` mit einem öffentlichen Widget pro Datei; nur von diesem Widget genutzte Helfer bleiben privat in seiner Datei. Reine Views ohne Riverpod liegen in `views/`, importieren weder `widgets/` noch `providers/` und brauchen je öffentlicher Widget-Klasse einen Use Case, dessen `path:` den Ordner der View spiegelt (`[Features]/<Feature>/<Unterordner>`, Regel in `src/app/AGENTS.md`, Abschnitt „App“); `ref` gibt es nur in `widgets/` und `providers/`. Höchstens 10 Dart-Dateien direkt in einem Ordner (generierte nicht mitgezählt), darüber Unterordner je Teilbereich mit englischem Namen innerhalb der Schichtordner (etwa `models/lists/`); Dateien ohne klaren Teilbereich bleiben im Elternordner. Tests spiegeln die Ordnerstruktur.
- Strukturprüfungen unter `test/app/architecture/` laufen in `flutter test`: Importe von Baukasten, Views und Widgetbook (`import_boundary_test.dart`), Abhängigkeitskette des Widgetbooks (`widgetbook_dependency_chain_test.dart`), Use Case je Komponente und reiner View im Pfad ihres Ordners (`use_case_completeness_test.dart`), `ref` nur in `widgets/` und `providers/`, keine eigenen Timer in Features, höchstens 250 Zeilen je Datei, höchstens 10 Dart-Dateien direkt je Ordner (`folder_size_test.dart`). Regeln und Ausnahmen stehen in `src/app/AGENTS.md`, Abschnitt „App“.
- Komponenten des Baukastens liegen unter `lib/app/ui_kit/components`, bekommen Texte, Icons und Callbacks als Parameter und brauchen einen Use Case im Widgetbook (`src/widgetbook`, `lib/use_cases/`). Varianten einer Komponente nur als benannte Enums mit festen Maßen und Farben, nie als freie `double`-, `Color`-, `EdgeInsets`- oder `TextStyle`-Parameter. Dialoge öffnet die App nur über `showConfirmationDialog`, `showSlideToConfirmDialog`, `showMessageDialog`, `showTextInputDialog` und `showAsyncTextInputDialog` des Baukastens, nie über `AlertDialog`.
- Insets und Ausrichtung direktional (`EdgeInsetsDirectional`, `AlignmentDirectional`).
- Antippbare Zeilen in einer Karte reichen bis an beide Kanten der Karte: Ihr seitlicher Einzug liegt innerhalb der Tippfläche (im `InkWell`, als `contentPadding`), nie als Abstand um sie herum, und die Karte schneidet den Druckeffekt an ihren runden Ecken ab (`CardGroup`, `CardSliver`).
- Tippflächen außerhalb einer Karte haben runde Ecken (`AppRadius.small` oder die Form der Komponente) und Luft um ihren Inhalt. Steht der Inhalt auf der Kante des übrigen Inhalts (Titel, Trennlinien, Seitenrand), reicht die Fläche mit `InkOutset` über sie hinaus, der Inhalt rückt nicht ein.
- Zeilen, die Auswahl oder Druckeffekt auf eine `Material` zeichnen (`ListTile`, `InkWell`, `Ink`), brauchen diese `Material` innerhalb der Scroll-Ansicht, sonst erscheinen beide auch jenseits ihres Rands; in Sheets bringt `BottomSheetFrame` sie mit.
- Erhöhte Flächen (`cardShadow`, `navigationShadow`) zeichnen ihre Kante im Dark Mode 1 px außerhalb ihrer Fläche: nie direkt an eine deckende Fläche setzen, die über sie gezeichnet wird (haftende Köpfe), oder an den Rand einer Scroll-Ansicht, sondern mindestens `AppSpacing.space4` Abstand halten. Ein fester Kopf über einer Scroll-Ansicht endet mit eigenem Abstand unter seinem letzten Element (`SubpageHeader` und `ScreenHeader` mit `AppSpacing.space8`), die Scroll-Ansicht darunter zieht ihn von ihrem oberen Innenabstand ab. Nur als `top` des `ScrollAwayHeader`, der über den Teil darunter gezeichnet wird, steht `ScreenHeader` ohne ihn (`hasBottomGap: false`).
- Future-liefernde Callbacks an `VoidCallback` explizit mit `unawaited(...)` – die Lints `discarded_futures`/`unawaited_futures` erkennen Arrow-Callbacks nicht. Fehler daraus landen über `PlatformDispatcher.onError` im Talker-Log (`main.dart`).
- Eigene `Semantics(excludeSemantics: true)` um Tap-Ziele brauchen `onTap`, sonst können Screenreader sie nicht auslösen.
