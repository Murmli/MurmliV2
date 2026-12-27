---
name: github-conventions
description: Vor dem Anlegen oder Ändern von GitHub-Issues und Pull Requests (auch vor `gh issue` und `gh pr`) und vor jeder Änderung unter `.github/` nutzen. Enthält die Konventionen dieses Projekts für Issues, Pull Requests und CI-Workflows.
---

# GitHub-Konventionen

Die Regeln zu Signieren und Hochladen der App in den Workflows stehen in [src/app/AGENTS.md](../../../src/app/AGENTS.md) („Apple“, „Google Play“), die zu `deploy-backend.yml` in [src/backend/AGENTS.md](../../../src/backend/AGENTS.md) („Aspire und Azure“), beide vor Änderungen an den jeweiligen Workflows lesen.

## GitHub-Issues

- Issues beschreiben Problem bzw. Anforderung rein fachlich: was, für wen,
  warum, erwartetes Verhalten, Akzeptanzkriterien. Kein Lösungsweg und keine
  Implementierungsskizze – außer der Ansatz wurde vorher explizit gemeinsam
  erarbeitet, dann kommt genau dieser abgestimmte Stand hinein.
- Keine Referenzen auf Dateien, Klassen oder andere Code-Stellen: Issues
  entstehen oft lange vor der Umsetzung, der Code bewegt sich weiter und die
  Referenzen veralten. Fachliche Begriffe statt Code-Symbole verwenden.
- Fließtext ohne harte Zeilenumbrüche schreiben – ein Absatz ist eine Zeile,
  GitHub bricht beim Rendern selbst um. Zeilenumbrüche nur, wo Markdown sie
  braucht (Absatzwechsel, Listen, Code-Blöcke).
- Vor dem Anlegen die fachliche Konzeption im Dialog schärfen: Unklarheiten,
  Edge-Cases und offene Entscheidungen aktiv ansprechen und klären – ein
  Issue wird erst angelegt, wenn keine Fragen offen sind.
- Bestehende Issues nie still umschreiben: Jede Änderung am Text bleibt
  sichtbar, entweder im Text selbst (Altes als `~~gestrichen~~` neben dem
  Neuen) oder als Kommentar unter dem Issue, der nennt, was sich geändert
  hat und warum.
- Hat ein Eltern-Issue Kinder (Epic mit Teilaufgaben), die Kinder als
  GitHub-Sub-Issues verknüpfen – nicht als Markdown-Liste oder Task-Liste
  mit `#123`-Links im Body: `gh issue create --parent <eltern-nummer>` beim
  Anlegen bzw. `gh issue edit <eltern-nummer> --add-sub-issue <nummer>`
  nachträglich.
- Jedes neue Issue bekommt beim Anlegen genau einen Issue-Type
  (`gh issue create --type <typ>`): `Bug` für fehlerhaftes oder
  unzuverlässiges Verhalten, `Feature` für Verhalten, das Nutzer bemerken,
  `Task` für alles ohne neues Verhalten für Nutzer (Updates, Umbau ohne
  sichtbare Änderung, Infrastruktur, CI, Tooling, Doku, Klärungen). Die Art
  trägt nur der Type, Labels wie `bug` oder `enhancement` gibt es nicht.
- Jedes neue Issue bekommt per `--label` jedes `area:`-Label, dessen Bereich
  sich für das erwartete Verhalten ändern muss, mehrere sind normal:
  `area: frontend` (App und Widgetbook), `area: backend` (API, Abgleich,
  Datenbank, Produktimport, Aspire und Azure), `area: auth` (Better Auth),
  `area: website` (Website), `area: admin` (Admin-Bereich, die Web-App in
  `src/admin`) und `area: documentation` nur, wenn Doku das eigentliche
  Ergebnis ist, nicht für die Doku, die jede Änderung mitzieht.
  Keine neuen Labels anlegen.
- Findet die Simulation oder eine andere Prüfung einen echten Fehler, im
  Produkt oder in der Prüfung selbst, zuerst ein Issue vom Type `Bug` anlegen,
  dann beheben; der Pull Request schließt es mit `Fixes #123`.

## Pull Requests

- PR-Titel sind immer auf Englisch und folgen nicht Conventional Commits –
  kein `feat:`/`fix:`-Prefix, sondern ein normaler beschreibender Titel
  (z.B. "Add retry logic to the sync job" statt "feat: add retry logic to
  the sync job").
- Für PR-Beschreibungen gilt wie bei Issues: Fließtext ohne harte
  Zeilenumbrüche – GitHub bricht beim Rendern selbst um.
- Gehört ein PR zu einem GitHub-Issue, steht das Closing-Keyword in der
  PR-Beschreibung – `Fixes #123` bei Bugs, sonst `Closes #123`; mehrere
  Issues bekommen je eine eigene Zeile.
- Standard ist eine leere PR-Beschreibung. Hinein kommen nur das
  Closing-Keyword (oben) und, soweit Titel, verlinktes Issue und Diff es
  nicht schon sagen, ein bis wenige Sätze zu Was und Warum sowie
  Reviewer-Wissen, das dem Diff nicht anzusehen ist: Breaking Changes,
  Migrations- oder Deploy-Schritte, manuell zu prüfendes Verhalten, bewusste
  Entscheidungen gegen das Naheliegende. Leitfrage vor jedem Satz: Sagt es
  Titel, Issue oder Diff schon? Wenn ja, weglassen – auch wenn die
  Beschreibung dann nur aus dem Closing-Keyword besteht oder leer bleibt.
- Verbotene Muster in PR-Beschreibungen – niemals schreiben, auch nicht in
  Varianten; die Liste ist beispielhaft, nicht abschließend:
  Boilerplate-Überschriften (`## Summary`, `## Changes`, `## Test plan`),
  Nacherzählung der Änderungen als Bullets oder Fließtext, Listen geänderter
  Dateien, Wiederholung von PR-Titel oder Issue-Text, Protokoll des eigenen
  Vorgehens oder Testens, Checklisten, Emojis, "Generated with"-Footer.
- Hängen die referenzierten Issues an einem Milestone, den PR demselben
  Milestone zuordnen (`gh pr edit <nummer> --milestone <titel>`). GitHub
  erlaubt nur einen Milestone pro PR – verteilen sich die Issues auf
  mehrere, nachfragen statt raten.
- Kommen nach dem Erstellen eines PRs weitere Anmerkungen, die thematisch zu
  diesem PR gehören, zuerst prüfen, ob der PR schon im Review ist:
  `gh pr view <nummer> --json reviewRequests,reviews`. Sind beide leer, den
  bestehenden PR aktualisieren (auf denselben Branch pushen) statt einen neuen
  zu eröffnen. Ist ein Reviewer assigned oder ein Review abgegeben, den PR
  nicht mehr anfassen, sondern die Änderung als neuen PR machen.

## CI

Hintergrund und Entscheidungen: [docs/ci.md](../../../docs/ci.md)

- Lasttests laufen nie in der CI.
- Läufe der Simulation werden nie ein Pflicht-Check, und der für Pull Requests nutzt nur feste Startwerte ([docs/ci.md](../../../docs/ci.md#simulation-des-abgleichs)).
- Funde mit Fix in transitiven Paketen beheben, solange die Pakete darüber noch eine verwundbare Version verlangen: Backend per direkter `PackageReference` (Version in `Directory.Packages.props`) im Projekt, das das oberste Paket der Kette referenziert, mit Kommentar zur Entfernung, Node-Projekte per `overrides` in `package.json` mit Eintrag unter „Entscheidungen“ ihrer Doku. Entfernen, sobald kein Paket der Kette mehr eine verwundbare Version verlangt ([docs/ci.md](../../../docs/ci.md#entscheidungen)).
- Funde ohne Fix unterdrücken: Backend per `<NuGetAuditSuppress>` im csproj, App (auch `src/app/Gemfile.lock`) per `[[IgnoredVulns]]` in `src/app/osv-scanner.toml`, Auth per `[[IgnoredVulns]]` in `src/auth/osv-scanner.toml`, Website per `[[IgnoredVulns]]` in `src/website/osv-scanner.toml`, Admin-Bereich per `[[IgnoredVulns]]` in `src/admin/osv-scanner.toml`, Widgetbook per `[[IgnoredVulns]]` in `src/widgetbook/osv-scanner.toml`.
- Concurrency nur in `ci.yml` setzen. Ausnahme: `deploy-backend.yml` und jeder weitere Workflow, der Dev ändert, bekommt die feste Gruppe `deploy-dev` mit `cancel-in-progress: false`, der aufrufende `deploy-backend`-Job in `ci.yml` keine. `deliver-app.yml` ändert Dev nicht und bekommt keine Gruppe `deploy-dev`, nur sein Android-Job hat die feste Gruppe `google-play-upload` mit `cancel-in-progress: false`. `deploy-widgetbook.yml` bekommt nur an seinem Job `Pages` die feste Gruppe `pages` mit `cancel-in-progress: false`, der aufrufende `deploy-widgetbook`-Job in `ci.yml` keine. Die beiden `sync-simulation-*.yml` haben einen eigenen Auslöser und setzen ihre Gruppe selbst.
- Jeder Job in `lint.yml`, `test.yml`, `build-app.yml` und `build-widgetbook.yml` trägt seine Bedingung `inputs.<Bereich>` im Called Workflow, nie am aufrufenden Job in `ci.yml`, sonst meldet sich der Pflicht-Check nie. Ein neuer Bereich unter `src/` oder eine neue Abhängigkeit zwischen Bereichen ändert im selben Commit die Zuordnung in `detect-changes.sh` (die einzige, sie gilt für Diff und Fingerabdruck) und die Tabelle in [docs/ci.md](../../../docs/ci.md#übersprungene-jobs). Ein neuer Bereich braucht außerdem seine Ausgaben in der Action `detect-changes` sowie Ausgaben, Suche und Speichern des Merkers in `ci.yml`.
- `remember-checked-areas` in `ci.yml` merkt sich einen Bereich als geprüft: Jeder neue Job in `ci.yml`, der einen Bereich prüft, kommt in dessen `needs` und in die Bedingung jedes Bereichs, den er prüft. Bekommt ein Workflow einen Job für einen weiteren Bereich, kommt er in dessen Bedingung. Sonst überspringt ein Pull Request ungeprüfte Bereiche. Der Job wird nie ein Pflicht-Check ([docs/ci.md](../../../docs/ci.md#schon-geprüfte-bereiche)).
- Wird der Basis-Branch eines Pull Requests von Hand geändert (etwa per `gh pr edit --base`), danach immer einen neuen Head pushen, auch ohne inhaltliche Änderung. Ein Re-run reicht nicht: Es bleiben Bereiche ungeprüft, die nur gegen die alte Basis übersprungen werden durften ([docs/ci.md](../../../docs/ci.md#übersprungene-jobs)).
- Debug-Symbole und R8-Mappings lädt nur `build-app.yml` mit dem Input `deliver` hoch (der iOS-Job legt damit zusätzlich die IPA als Artifact für `deliver-app.yml` ab, der Android-Job das App-Bundle als Artifact `android-aab`), `ci.yml` setzt ihn nur bei Push auf `main`. `dart run sentry_dart_plugin` und sentry-cli nie lokal oder in Pull Requests aufrufen und die Gradle-Property `sentryUploadProguardMapping` dort nie setzen, auch nicht durch Agents (das Gradle-Plugin ruft sentry-cli in jedem Release-Build selbst auf, ohne die Property nur im Dry-Run mit `--no-upload`). `SENTRY_AUTH_TOKEN` liegt nur im Environment `development`, Jobs nennen es nur bei `deliver` und mit `deployment: false`.
- GitHub Pages veröffentlicht nur `deploy-widgetbook.yml` (aus `ci.yml` nur bei Push auf `main`, nach allen Checks, parallel zu `deliver-app`; `deploy-backend` wartet nicht auf `build-app` und `build-widgetbook`), und zwar nur das Artifact `github-pages` desselben Laufs, das `build-widgetbook.yml` nur mit dem Input `publish` hochlädt; `ci.yml` setzt ihn nur bei Push auf `main`.
- Release-Builds in `build-app.yml` behalten `--split-debug-info=build/debug-info` (gleich `symbols_path` im Abschnitt `sentry:` der `src/app/pubspec.yaml`) und laufen ohne `--obfuscate`.
- Jede Datei mit Secrets oder Schlüsseln, die ein Job in `build-app.yml` oder `deliver-app.yml` schreibt (auch indirekt über fastlane), löscht dessen letzter Step „Remove signing secrets“ (`if: always()`). Neue solche Dateien dort ergänzen.
