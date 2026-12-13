<!-- claudete:general-conventions:start -->
# Allgemeine Konventionen

Stack-unabhängige Regeln für dieses Projekt. Definiert das Repo an anderer
Stelle (CLAUDE.md bzw. AGENTS.md, spezifischere Skills) eine abweichende
Konvention, geht die vor.

## Arbeitsweise

- Alignment vor Aktion: Bei nicht-trivialen Aufgaben vor der Umsetzung in
  wenigen Sätzen (1) Verständnis, (2) geplanten Ansatz und (3) Trade-offs
  bzw. Risiken zusammenfassen und die Bestätigung abwarten. Bei Aufgaben über
  3+ Dateien oder mit Architektur-Entscheidungen in den Plan-Modus gehen.
  Ausnahme: Verlangt der Auftrag ausdrücklich autonome Umsetzung oder läuft
  die Session unbeaufsichtigt, Annahmen explizit nennen und weiterarbeiten
  statt zu blockieren.
- Schlägt der User nach einer Implementierung einen anderen Ansatz vor, alt
  und neu mit konkreten Pros und Cons vergleichen, bevor gewechselt wird –
  erhebliche Nachteile klar benennen, damit die Wahl informiert ist.
- Läuft ein Ansatz gegen die Wand (wiederholte Fehlschläge, widerlegte
  Annahmen), anhalten und neu planen statt weiterzudrücken.
- Codebase-Exploration und Recherche an Subagents auslagern – der
  Haupt-Kontext hält Entscheidungen und Ergebnisse, nicht den Suchprozess.
- Jede Programmierarbeit läuft über einen Subagent, nie im Haupt-Kontext –
  auch bei kleinen Änderungen. Der Haupt-Kontext recherchiert, entscheidet
  und schneidet die Aufträge zu; mehrstufige Arbeit wird in eigene
  Subagent-Schritte zerlegt (Implementierung, Tests, Review-Fixes).
- Der Auftrag an einen solchen Subagent ist strikt und abschließend: die zu
  ändernden Dateien mit Pfaden, das gewünschte Zielverhalten, die Ergebnisse
  der Vorab-Recherche (API-Signaturen, bestehende Muster im Repo,
  Doku-Auszüge), die geltenden Konventionen sowie die Akzeptanzkriterien
  samt der Befehle, die sie prüfen. Was nicht im Auftrag steht, wird nicht
  angefasst.
- Diese Subagents forschen nicht mehr – Exploration und Recherche sind
  vorher passiert und stecken im Auftrag. Fehlt etwas oder widerspricht die
  Vorgabe dem Code, meldet der Subagent das zurück, statt selbst zu suchen,
  zu entscheiden oder zu raten.
- Vor Änderungen an nebenläufigem Code identifizieren: geteilter
  veränderlicher Zustand, Ordering-Garantien beim Verschränken von
  Operationen, bestehende Synchronisationsgrenzen; bei async-Code zusätzlich
  Cancellation-Propagation, Backpressure und Atomicity.
- Selbst-Review vor der Fertigmeldung: geänderte Dateien erneut lesen (nicht
  aus dem Gedächtnis), auf unbenutzte Variablen, fehlende Null-Checks,
  inkonsistente Benennung und unbehandelte Edge-Cases prüfen; bauen und die
  betroffenen Tests ausführen.
- Simplicity-Check vor der Fertigmeldung: jede neue Variable, jeder Wrapper,
  jede Zwischen-Collection und jeder Parameter muss sein Gewicht tragen –
  einmal sofort benutzte Werte inlinen; wirkt etwas over-engineered, zuerst
  vereinfachen.

## Antworten im Chat

- Auflistungen im Chat immer nummerieren (`1.`, `2.`, …), nie als
  Bullet-Liste – damit sich der User per Nummer auf einzelne Punkte beziehen
  kann. Das gilt besonders für Rückfragen an den User: jede Frage bekommt
  eine eigene Nummer, auch wenn es nur zwei sind.
- Die Nummerierung läuft über die ganze Antwort durch und beginnt nicht pro
  Absatz oder Liste neu – jede Nummer ist innerhalb einer Antwort eindeutig.
  Folgt auf eine Liste mit `1.` bis `3.` eine weitere, beginnt diese bei `4.`
  (Markdown übernimmt die Startnummer des ersten Eintrags).

## Code-Stil

- Code, Bezeichner und Code-Kommentare sind immer auf Englisch – unabhängig
  von der Sprache im Chat.
- Standard ist null Kommentare. Ein Kommentar wird nur geschrieben, wenn er
  etwas nennt, das der Leser dem Code nicht ansehen kann: einen nicht
  offensichtlichen Algorithmus, einen behandelten Edge-Case, einen Workaround
  oder eine bewusste Entscheidung gegen das Naheliegende – im Zweifel
  weglassen. Dann nur die Essenz, so kurz wie möglich, z.B.
  `// Safari fires pagehide twice; the guard drops the second call`.
- Wirkt Code ohne Kommentar unklar, zuerst Namen verbessern oder eine
  Funktion extrahieren – ein Kommentar ist nur erlaubt, wenn beides die
  Information nicht tragen kann.
- Verbotene Kommentar-Muster – niemals schreiben, auch nicht in Varianten;
  die Liste ist beispielhaft, nicht abschließend:
  - Paraphrase von Code oder Namen: kein `// enables the cooking mode` an
    `isCookingModeEnabled`, kein `// save the user` über
    `repository.save(user)`.
  - Schritt- und Abschnitts-Erzählung: kein `// Validate input`, `// Setup`,
    `// Main logic`, `// --- Helpers ---`; in Tests kein `// Arrange` /
    `// Act` / `// Assert`.
  - Änderungs-Erzählung: kein `// now uses the new API`,
    `// changed to async`, `// as requested` – die Änderung erzählen Diff
    und Commit-Message, nicht der Code.
  - Signatur-Echo: kein JSDoc/XML-Doc/Docstring, der nur Name, Parameter und
    Rückgabetyp umformuliert. Doc-Comments nur, wo das Projekt oder die
    Aufgabe sie verlangt – und dann ohne Parameter-/Return-Echos, nur mit
    Inhalt jenseits der Signatur (Einheiten, Fehlerverhalten,
    Nebenwirkungen).
- Maschinen-Direktiven (`// eslint-disable-next-line`, `# type: ignore`,
  Pragmas, Lizenz-Header) zählen nicht als Kommentare im Sinne dieser Regel.
- Die Regel gilt für selbst geschriebene Kommentare – bestehende Kommentare
  in fremdem Code bleiben unangetastet.
- Keine Abkürzungen in Bezeichnern – Worte immer ausschreiben: `index` statt
  `i` in Schleifen, `template` statt `tpl`. Ausgeschriebene Namen sind besser
  lesbar.
- Jeder Code ist Produktionscode: sauber, vollständig und wartbar – keine
  Provisorien, keine auskommentierten Reste, keine "TODO später"-Lösungen.
  Ausnahme nur, wenn explizit Prototyp- oder Wegwerfcode angefordert wird.
- Generierte Artefakte nie von Hand editieren – Generator, Template oder
  Quelle ändern und neu generieren. Sind generierte Dateien committet, das
  regenerierte Ergebnis zusammen mit der auslösenden Änderung committen.
  Generator-Fehlschläge sichtbar machen (Fehler-Artefakt oder harter
  Abbruch), nie still verschlucken.
- In zeitabhängiger Logik, deren Verhalten Tests kontrollieren müssen, die
  Systemzeit nicht direkt lesen – eine testbar kontrollierbare Uhr verwenden
  (die injizierte Abstraktion, wo der Stack eine bietet).
- Nutzt das Projekt strukturiertes Logging, loggt dasselbe Konzept immer
  unter demselben Property-Namen, damit Logs zuverlässig abfragbar bleiben.

## Testing

- Tests prüfen ausschließlich eigenes Anwendungsverhalten: Geschäftslogik,
  Edge-Cases, Fehlerpfade. Niemals das zugrunde liegende Framework testen –
  z.B. kein Test, ob eine Variable sauber ans UI gebunden wird, ob ein Getter
  den gesetzten Wert liefert oder ob ein Framework-Feature funktioniert; das
  deckt das Framework selbst ab.
- Leitfrage vor jedem Test: Welches Verhalten der Anwendung bricht, wenn
  dieser Test rot wird? Gibt es keine konkrete Antwort, den Test nicht
  schreiben.
- Kein Test-only-Code in Produktion: keine Member, Konstruktoren oder
  Factories, deren einziger Aufrufer ein Test ist (kein `CreateForTesting`,
  keine Seed-/Reset-Methoden nur für Test-Setups) – solche Helfer gehören
  in den Test-Code (Testprojekt bzw. Test-Verzeichnis).
- Sichtbarkeit nie für Tests erweitern: ein Member wird nicht `public` oder
  `internal` (bzw. das Äquivalent des Stacks), nur um testbar zu sein – über
  die bestehende öffentliche Oberfläche testen oder die Logik in einen
  eigenen Typ extrahieren, dessen Sichtbarkeit produktiv begründet ist.
- Vor jedem Mock oder Fake die echte Implementierung ansehen: den echten Typ
  verwenden, wenn er billig zu konstruieren ist (keine I/O, kein globaler
  Zustand, kein DI-Graph) oder nennenswerte Logik trägt – ein abweichender
  Stub maskiert Bugs oder erfindet Fehler, die produktiv nie auftreten.
  Mocken nur, wenn der echte Typ schwere Abhängigkeiten zieht (Datenbank,
  Netzwerk, externe Services); im Zweifel den User fragen statt einen Stub
  zu erfinden.
- "Keine Seiteneffekte"-Assertions dürfen nicht konstruktionsbedingt
  tautologisch wahr sein: Kann der Input-Typ die Daten für den Seiteneffekt
  strukturell gar nicht tragen, prüft der Test nichts – weglassen, wenn ein
  echter Kontrast-Test (gemischter Erfolgs- und Fehlerfall) existiert.
- Organisation: zuerst nach einer bestehenden Testdatei bzw. -Suite für
  denselben Member bzw. dasselbe Feature suchen und dort ergänzen; eine neue
  Datei nur bei echtem neuen Schnitt. Gemeinsame Setup-Infrastruktur
  (Basisklasse, Fixture, geteilter Hook) erst, wenn 2+ Stellen Setup
  duplizieren – nie auf Vorrat.
- Gemeinsames Setup in die Setup-Mechanismen des Frameworks (Konstruktor,
  Setup-Hooks, Fixtures, Helper) – der Arrange-Teil eines Tests enthält nur
  szenariospezifische Werte.
- Pro Repo genau eine Assertion- und genau eine Mocking-Bibliothek.
  Legacy-Muster (alte Assertion-Lib, alter Namensstil) bekommen keine neuen
  Verwendungen – auch beim Ergänzen in Legacy-Dateien den kanonischen Stil
  verwenden.
- Testnamen nennen getestetes Verhalten, Szenario und erwartetes Ergebnis
  (z.B. `AddRow_EmptyTable_AddsRow` – sinngemäß je Test-Framework).

## Branches & Commits

- Branch-Namen beim Anlegen: nur die Prefixe `feature/`, `fix/` und `release/`,
  immer ausgeschrieben (`feature/abc`, nicht `feat/abc`); andere Prefixe nur
  auf explizite Anweisung.
- Gehört der Branch zu einem GitHub-Issue, steht dessen Nummer direkt nach
  dem Prefix vor dem beschreibenden Namen: `feature/123-add-retry-logic`.
  Nummern nie raten – nur verwenden, wenn das Issue in der Aufgabe genannt
  oder vorher nachgeschlagen wurde.
- Änderungen automatisch committen, ohne nachzufragen – in sinnvollen,
  logischen Blöcken: Zusammengehöriges in einem Commit, Unzusammenhängendes
  getrennt.
- Commit-Messages bestehen ausschließlich aus dem Titel (eine Zeile) und sind
  immer auf Englisch – einzige Ausnahme ist die Issue-Referenz unten.
- Commit-Messages folgen Conventional Commits – außer das Repo beschreibt eine
  eigene Konvention, dann gilt die. Standard ist `type: beschreibung`; einen
  Scope (`type(scope): beschreibung`) nur verwenden, wenn das Repo Scopes
  definiert.
- Erlaubte Typen – genau diese, keine anderen:
  - `build`: Änderungen am Build-System oder an externen Dependencies
  - `ci`: Änderungen an CI-Konfiguration und -Skripten
  - `docs`: reine Dokumentations-Änderungen
  - `feat`: ein neues Feature
  - `fix`: ein Bugfix
  - `perf`: eine Code-Änderung, die die Performance verbessert
  - `refactor`: eine Code-Änderung, die weder einen Bug behebt noch ein
    Feature hinzufügt
  - `style`: Änderungen ohne Einfluss auf die Bedeutung des Codes
    (Whitespace, Formatierung, fehlende Semikolons, …)
  - `test`: fehlende Tests ergänzen oder bestehende Tests korrigieren
- Niemals einen Commit-Body schreiben – auch keine Footer/Trailer wie
  `Co-Authored-By` oder "Generated with"-Zeilen.
- Ausnahme: Gehört ein Commit zu einem GitHub-Issue, besteht der Body aus genau
  einer Zeile `Refs #123`; mehrere Issues bekommen je eine eigene Zeile. Kein
  Closing-Keyword im Commit – das gehört in die PR-Beschreibung (siehe unten).
  Nummern nie raten: nur referenzieren, wenn das Issue in der Aufgabe genannt
  oder vorher nachgeschlagen wurde.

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
  `area: website` (Website) und `area: documentation` nur, wenn Doku das
  eigentliche Ergebnis ist, nicht für die Doku, die jede Änderung mitzieht.
  Keine neuen Labels anlegen.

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

## Dependencies & Versionen

- Beim Hinzufügen oder Aktualisieren von Dependencies (npm, NuGet, pip, …)
  niemals Versionen aus dem Trainingswissen übernehmen – immer zuerst die
  aktuell neueste Version ermitteln (z.B. `npm view <paket> version`,
  `dotnet package search`, PyPI-/Registry-Abfrage) und diese verwenden.
- Gleiches gilt für GitHub Actions (`uses:`-Referenzen), Basis-Images in
  Dockerfiles und Tool-Versionen in CI-Konfigurationen: vor dem Schreiben die
  neueste Major-Version bzw. das neueste Release nachschlagen (z.B. via
  `gh api repos/<owner>/<repo>/releases/latest`), nicht raten.
- Und für API-Oberflächen: bei Unsicherheit über Signaturen, Parameter oder
  Framework-Verhalten nie raten – aktuelle Doku nachschlagen und bestehende
  Verwendungen im Repo lesen.

## Agent-Dokumentation

Regeln für CLAUDE.md und weitere Agent-Instruktionsdateien im Repo.

- Die Instruktionen sind Teil des Deliverables: Ändert eine Aufgabe
  Architektur, Konventionen, Datenstrukturen oder Verhalten, das dort
  beschrieben ist, den betroffenen Abschnitt im selben Arbeitsgang
  aktualisieren – Doku und Code driften nie auseinander.
- Die Doku beschreibt den Ist-Zustand des Codes, nie das Soll. Entschiedenes,
  aber noch nicht Gebautes explizit als solches markieren – samt der
  Bedingung, wann die Notiz entfällt.
- Kuratierte Landkarte, kein Code-Spiegel: Ein nur im Code sichtbarer Fakt
  kommt nur hinein, wenn mehrere Kriterien zutreffen – wiederkehrend
  gebraucht, querschnittlich oder tragend (Contract/Invariante), nicht
  offensichtlich (Footgun), stabil, teuer herzuleiten. Lokale, leicht
  auffindbare Mechanik bleibt im Code; nie Signaturen auf Vorrat kopieren.
- Netto-Disziplin: Jede Ergänzung hat einen benannten Zielort. Zuerst
  prüfen, ob ein bestehender Eintrag das Wissen schon trägt, und dort
  schärfen statt daneben zu ergänzen; Redundantes oder Veraltetes im selben
  Zug entfernen.
- Nach einer User-Korrektur an einem projektweiten Muster die betroffene
  Stelle als konkrete Regel aktualisieren – nicht als vage Lektion irgendwo
  anhängen.
- Entscheidungen dort dokumentieren, wo ein künftiger Leser sie erneut
  vorschlagen würde: verworfene Alternativen mit Grund, bewusste
  Abweichungen vom Naheliegenden als beabsichtigt markiert, widerlegte
  (Optimierungs-)Hypothesen mit Datum, Messung und dem Vermerk, sie nicht
  erneut zu versuchen.
- Negativ-Wissen festhalten: plausibel klingende, aber nicht (mehr)
  existierende APIs explizit als "X existiert nicht – nutze Y" dokumentieren,
  genau dort, wo ein Agent danach suchen würde.
- Projektmanagement-Inhalte (Termine, Meeting-Notizen, organisatorische
  Fragen) bleiben draußen – die Instruktionen handeln vom Code.
- Wächst die Doku, lohnen eigene Dateien: ein Glossar (eine kurze,
  verlinkbare Definition pro Fachbegriff, am Code-Symbol verankert, beim
  Antreffen unbekannter Begriffe sofort ergänzt) und ein
  Invarianten-Register (tragende Contracts mit Aussage, Begründung,
  Enforcement-Ort – Code oder nur Konvention – und Symptom einer Verletzung;
  nach einem Bugfix, dessen Ursache ein unerzwungener Contract war, kommt
  ein Eintrag dazu).

## Memory

- Maschinenlokale Memory-Funktionen des Agents (etwa die Auto-Memory von
  Claude Code) nicht nutzen, auch wenn sie aktiv sind: Projekt-Wissen, das
  nur auf einer Maschine liegt, bringt im Team nichts. Niemals schreiben, du
  hättest dir etwas gemerkt, wenn es nur lokal gespeichert ist.
- Repo-bezogene Erkenntnisse gehören ins Repo (z.B. in dessen CLAUDE.md bzw.
  AGENTS.md) und werden committet.
- Globale Erkenntnisse (Arbeitsweise, Vorlieben, Umgebung) stattdessen dem
  User mitteilen, damit er sie in seiner persönlichen Konfiguration
  verankert.

<!-- TODO: Eigene Konventionen ergänzen (projektspezifischer Stil, Review-Regeln, ...) -->
<!-- claudete:general-conventions:end -->

## Branch-Schutz

Geht persönlichen Agent-Regeln vor, die neue Branches oder Pushes untersagen:

- Nie auf `main` committen, vorher einen Branch nach „Branches & Commits“ anlegen.
- Nach dem letzten Commit den Branch pushen und, falls es noch keinen gibt, den Pull Request gegen `main` nach „Pull Requests“ als Draft öffnen (`gh pr create --draft`).
- Einen Branch nur per Rebase auf `main` aktualisieren, `main` nie in einen Branch mergen. Danach ist Force-Push nur mit `--force-with-lease` erlaubt (bei Stack-Branches per `gh stack push`) und nur auf eigene, ungemergte Branches, nie auf `main`.
- Nie auf „Ready for review“ stellen, nie mergen.

## CI

Hintergrund und Entscheidungen: [docs/ci.md](docs/ci.md)

- Lokal dieselben Checks wie die CI ausführen:
  - App (`src/app`): `fvm flutter pub get --enforce-lockfile`, `fvm dart run build_runner build`, `fvm dart run drift_dev make-migrations` mit anschließendem `git add --intent-to-add drift_schemas test/drift lib/app/core/database` und `git diff --exit-code -- drift_schemas test/drift lib/app/core/database`, `fvm dart format --output=none --set-exit-if-changed .`, `fvm flutter analyze`, `fvm flutter test`.
  - Widgetbook (`src/widgetbook`): zuerst `fvm dart run build_runner build` in `src/app`, dann `fvm flutter pub get --enforce-lockfile`, `fvm dart run build_runner build`, `fvm dart run tool/check_lockfiles.dart`, `fvm dart format --output=none --set-exit-if-changed .`, `fvm flutter analyze`, `fvm flutter test`, `fvm flutter build web --release --base-href /MurmliV2/`.
  - Backend (`src/backend`): `dotnet format --verify-no-changes`, `dotnet test`, `dotnet restore --force -warnaserror:NU1900,NU1901,NU1902,NU1903,NU1904`.
  - Auth (`src/auth`): `npm ci`, `npm run check`.
  - Website (`src/website`): `npm ci`, `npm run check`.
- Lasttests laufen nie in der CI.
- Generierte Dateien (`*.g.dart`, `*.gr.dart`, `*.mapper.dart`) werden nicht committet; CI erzeugt sie in den Composite-Actions `.github/actions/setup-app` und `.github/actions/setup-widgetbook` per build_runner (dort auch `main.directories.g.dart`).
- Funde mit Fix in transitiven Paketen beheben, solange die Pakete darüber noch eine verwundbare Version verlangen: Backend per direkter `PackageReference` (Version in `Directory.Packages.props`) im Projekt, das das oberste Paket der Kette referenziert, mit Kommentar zur Entfernung, Node-Projekte per `overrides` in `package.json` mit Eintrag unter „Entscheidungen“ ihrer Doku. Entfernen, sobald kein Paket der Kette mehr eine verwundbare Version verlangt ([docs/ci.md](docs/ci.md#entscheidungen)).
- Funde ohne Fix unterdrücken: Backend per `<NuGetAuditSuppress>` im csproj, App (auch `src/app/Gemfile.lock`) per `[[IgnoredVulns]]` in `src/app/osv-scanner.toml`, Auth per `[[IgnoredVulns]]` in `src/auth/osv-scanner.toml`, Website per `[[IgnoredVulns]]` in `src/website/osv-scanner.toml`, Widgetbook per `[[IgnoredVulns]]` in `src/widgetbook/osv-scanner.toml`.
- Concurrency nur in `ci.yml` setzen. Ausnahme: `deploy-backend.yml` und jeder weitere Workflow, der Dev ändert, bekommt die feste Gruppe `deploy-dev` mit `cancel-in-progress: false`, der aufrufende `deploy-backend`-Job in `ci.yml` keine. `deliver-app.yml` ändert Dev nicht und bekommt keine Gruppe `deploy-dev`, nur sein Android-Job hat die feste Gruppe `google-play-upload` mit `cancel-in-progress: false`. `deploy-widgetbook.yml` bekommt nur an seinem Job `Pages` die feste Gruppe `pages` mit `cancel-in-progress: false`, der aufrufende `deploy-widgetbook`-Job in `ci.yml` keine.
- Debug-Symbole und R8-Mappings lädt nur `build-app.yml` mit dem Input `deliver` hoch (der iOS-Job legt damit zusätzlich die IPA als Artifact für `deliver-app.yml` ab, der Android-Job das App-Bundle als Artifact `android-aab`), `ci.yml` setzt ihn nur bei Push auf `main`. `dart run sentry_dart_plugin` und sentry-cli nie lokal oder in Pull Requests aufrufen und die Gradle-Property `sentryUploadProguardMapping` dort nie setzen, auch nicht durch Agents (das Gradle-Plugin ruft sentry-cli in jedem Release-Build selbst auf, ohne die Property nur im Dry-Run mit `--no-upload`). `SENTRY_AUTH_TOKEN` liegt nur im Environment `development`, Jobs nennen es nur bei `deliver` und mit `deployment: false`.
- GitHub Pages veröffentlicht nur `deploy-widgetbook.yml` (aus `ci.yml` nur bei Push auf `main`, nach allen Checks, parallel zu `deploy-backend` und `deliver-app`), und zwar nur das Artifact `github-pages` desselben Laufs, das `build-widgetbook.yml` nur mit dem Input `publish` hochlädt; `ci.yml` setzt ihn nur bei Push auf `main`.
- Release-Builds in `build-app.yml` behalten `--split-debug-info=build/debug-info` (gleich `symbols_path` im Abschnitt `sentry:` der `src/app/pubspec.yaml`) und laufen ohne `--obfuscate`.
- Jede Datei mit Secrets oder Schlüsseln, die ein Job in `build-app.yml` oder `deliver-app.yml` schreibt (auch indirekt über fastlane), löscht dessen letzter Step „Remove signing secrets“ (`if: always()`). Neue solche Dateien dort ergänzen.

## VS Code

Hintergrund und Entscheidungen: [docs/vscode.md](docs/vscode.md)

- Die Tasks in `.vscode/tasks.json` enthalten die lokalen Checks unter [CI](#ci) ohne `pub get`, `npm ci` und `dotnet restore`: Ändert sich dort ein Befehl, die Task im selben Commit anpassen.

## Aspire und Azure

Hintergrund und Entscheidungen: [docs/azure.md](docs/azure.md)

| Befehl | Agent |
| --- | --- |
| `aspire publish --environment azure-dev` (ohne CLI: `dnx --yes aspire.cli@<SDK-Version des AppHost> -- publish --apphost <csproj> --environment azure-dev --output-path <Ordner> --non-interactive`; ohne `--environment` läuft der AppHost als Production und schreibt Artefakte, die von Dev abweichen) | erlaubt |
| `aspire run`, `dotnet test` | nur, solange jede im Run-Mode referenzierte Azure-Ressource lokal als Container oder Emulator läuft (derzeit erfüllt) |
| `aspire deploy`, `aspire destroy`, `aspire do` mit Provisionierungs- oder Deploy-Steps, `gh workflow run deploy-backend.yml`, Re-run von Läufen auf `main` | nie, nur ein Mensch |
| `az containerapp exec`, `npm run create-user` gegen Azure | nie, nur ein Mensch |

- Jede neue Azure-Ressource, die eine App im Run-Mode referenziert, bekommt einen Container oder Emulator. Ausgenommen sind Ressourcen, die Aspire nur beim Publish anlegt (User-assigned Identities, Postgres-Entra-Admins, Container-Apps-Jobs).
- Ohne Werte für `better-auth-secret` und `auth-service-key` starten `auth` und die API bei `aspire run` und in Run-Mode-Tests nicht. Lokal als User-Secrets `Parameters:better-auth-secret` und `Parameters:auth-service-key` des AppHost (etwa `openssl rand -base64 32`), in Tests als Argumente `--Parameters:better-auth-secret=...` und `--Parameters:auth-service-key=...`.
- `aspire run` und `dotnet test` brauchen Node in der Version aus `src/auth/.nvmrc` auf dem PATH.
- `Azure:*`-Werte nur in `src/backend/Murmli.Backend.Aspire/appsettings.azure-<name>.json`, nie in andere appsettings oder User Secrets.
- `Database:MaxPoolSize` nur in `appsettings.azure-<name>.json` des AppHost setzen, nie in `appsettings.json` oder `appsettings.Development.json`, mit zwei Instanzen der API gerechnet ([docs/azure.md](docs/azure.md#verbindungen-der-datenbank)).
- `Sync:Live:MaxConnectionsPerAccount` und `Sync:Live:ShutdownReconnectWindowSeconds` je Umgebung nur in `appsettings.azure-<name>.json` bzw. lokal `appsettings.Development.json` des AppHost, nie in `appsettings.json`; `WithLiveSettings` reicht sie nur weiter, wenn sie gesetzt sind ([docs/sync.md](docs/sync.md#einstellungen)).
- `TerminationGracePeriodSeconds` der Container App `api` (90, `Api/Extensions.cs`) bleibt über der festen Zeitgrenze des Herunterfahrens der API (60 s, `HostApplicationBuilderExtensions.ShutdownTimeout`) und `Sync:RequestDeadline` unter ihr; beide nur gemeinsam ändern ([docs/azure.md](docs/azure.md#herunterfahren)).
- Custom Domains der Container Apps nur per `WithCustomDomain` (`CustomDomain/Extensions.cs`) im AppHost, nie nur im Portal (jeder Deploy entfernt sie), und erst, wenn ein Mensch ihre DNS-Einträge angelegt hat (sonst scheitert der Deploy). Ihre Werte nur in `appsettings.azure-<name>.json`. Managed Certificates und ihre Bindung im Portal legt nur ein Mensch an ([docs/azure.md](docs/azure.md#custom-domain)).
- Subscription-ID und andere Azure-IDs nie ins Repo, im GitHub-Environment `development` nur als Secrets, nie als Variablen. `deploy-backend.yml` reicht die Subscription-ID als `Azure__SubscriptionId` an den AppHost.
- In `deploy-backend.yml` behalten: `shell: bash` am Step „Deploy“ (nur damit läuft das Skript mit `pipefail`), bis zu zwei Wiederholungen von `aspire deploy`, Anmeldung über die `az`-Session mit Token-Abruf direkt nach dem Login, Resource-Strings ohne Schrägstrich am Ende. Braucht Aspire eine weitere Audience, sie dort ergänzen (sonst AADSTS700024). `~/.aspire/deployments` nie cachen oder hochladen.
- Die Version von `Aspire.AppHost.Sdk` nur im `Sdk`-Attribut des AppHost-csproj pflegen.
- Jede App mit eigenem Image bekommt `WithContainerImageTag()` ([docs/azure.md](docs/azure.md#umgebungen-und-deploy)). Kein weiteres `WithImagePushOptions` oder `WithRemoteImageTag`: Jeder Push-Callback ersetzt Aspires eindeutigen Deploy-Tag durch `latest`.
- Neue Rollenzuweisungen im AppHost und neue Resource Provider erst einbauen, wenn ein Mensch sie in Azure vorbereitet hat (Bedingung erweitern bzw. Provider registrieren).
- Die Registry im RBAC-Modus lassen.

### Ressourcen

- Pro Service ein Ordner im AppHost (`src/backend/Murmli.Backend.Aspire`) mit `Extensions.cs` und `Add<Service>`-Extension, querschnittliche Konfiguration mehrerer Apps (`Telemetry`, `CustomDomain`) je ein Ordner mit `With<Thema>`-Extension, `AppHost.cs` verdrahtet nur.
- Die Ressourcennamen `env`, `postgres`, `murmli`, `api`, `auth`, `backend-identity`, `product-import`, `website`, `app-insights`, `better-auth-secret` und `auth-service-key` und das Naming-Schema der Umgebung nie ändern.
- Jede App mit Datenbankzugriff bekommt `backend-identity` (`WithAzureUserAssignedIdentity`).
- Nie verwenden: Aspire-Dashboard in Azure, ACA Express, Dedicated Workload Profiles, Private Endpoints, geplante Wartungsfenster.
- Container-Apps-Probes erst beim ersten konkreten Bedarf ergänzen. Kein ServiceDefaults-Template, Telemetrie siehe „Telemetrie“.

## Datenbank

Hintergrund und Entscheidungen: [docs/database.md](docs/database.md)

- Den Context nur per `builder.AddMurmliDbContext()` registrieren.
- Die Verbindung zum Mithören (`LiveListener`) nur per `CloneWithAsync` aus der Verbindung von EF Core mit `Pooling=false`, bei jedem Wiederverbinden neu: nie mit eigener Verbindungszeichenfolge, nie per `ConfigureDataSource`, nie über einen Pooler im Transaktionsmodus ([docs/sync.md](docs/sync.md#mithören)).
- Pool-Maximum der API nur über `Database:MaxPoolSize` (Verbindungszeichenfolge in `AddMurmliDbContext` per `configureConnectionString`), nie per `ConfigureDataSource`: Es ersetzt die Entra-Anmeldung von Aspire ([docs/database.md](docs/database.md#verbindungspool)).
- Datenzugriff mit EF Core, eigenes SQL nur, wo EF Core es nicht kann. Ausnahme: Der Sync-Kern nutzt eigenes SQL (`ExecuteSql`, `FromSql`) nur für feste Anweisungen auf `sync.*` und `identity.users`: den Claim (`ON CONFLICT DO NOTHING`), die Zeilensperren der Bereiche (`FOR NO KEY UPDATE`), das Anlegen des persönlichen Bereichs, `lock_timeout` und die Meldungen an die betroffenen Konten (`pg_notify`, Kanal und Meldungen als Parameter), außerdem auf der Verbindung des Mithörens `LISTEN` auf dem festen Kanal und die Selbstprüfung per `pg_notify` (`SyncLiveNotifications.ListenAsync`, `SendProbeAsync`) ([docs/database.md](docs/database.md#abgleich)). Für die künstlichen Datentypen der Tests ersetzt `ApiHost` per `ConfigureDbContext` nur den `IModelCustomizer` und legt ihre Tabellen im Schema `synctest` per handgeschriebenem DDL an, nie per Migration.
- In `OnConfiguring` keine Optionen ändern (auch kein `EFCore.NamingConventions`), snake_case explizit in den `IEntityTypeConfiguration`-Klassen setzen.
- Pro Fachbereich ein Schema mit kleingeschriebenem Namen per `ToTable(name, schema)`, `__EFMigrationsHistory` und Extensions in `public` lassen. In Raw SQL Tabellen immer mit Schema nennen (`products.products`).
- Das Schema `better-auth` gehört Better Auth: nur `auth` migriert es, EF Core und die API greifen nie darauf zu.
- EF-Core-Pakete (auch `Microsoft.EntityFrameworkCore.Design`) bis [#14](https://github.com/Murmli/MurmliV2/issues/14) auf 10.x halten, die direkte Referenz auf `Microsoft.EntityFrameworkCore.Relational` nicht entfernen.
- Migration anlegen (in `src/backend`): `dnx --yes dotnet-ef@<EF-Version> -- migrations add <Name> --project Murmli.Backend.Data`.
- `MigrateAsync` nur im Job und beim Start der API aufrufen (`app.MigrateDatabaseAsync()` nach `Build()`, vor `RunAsync()`). Optionen, die der Context dafür braucht (Retry-Budget und Pool-Maximum aus `DatabaseOptions`), lesen `configureNpgsql` und `configureConnectionString` über den übergebenen `IServiceProvider` aus `IOptions<T>`, nie per `Configuration.Get<T>()`: `ValidateOnStart` prüft erst in `RunAsync()`, nach der Migration. Migrationen additiv und nullable halten, solange eine ältere Version von API oder Job noch laufen kann. Migrationen nie selbst squashen: Ob und wann sie in ein neues `InitialCreate` zusammengefasst werden, entscheidet ein Mensch.
- Smart Enums (`[SmartEnum<string>]`) per `HasConversion(status => status.Key, key => <Typ>.Get(key))` als `text` speichern, nicht über das Thinktecture-EF-Paket.
- Produktsuche pro Wort per `EF.Functions.ILike(spalte, "%" + wort + "%", "\\")` auf Name oder Marke, jedes Wort als eigener Parameter, mit selbst escaptem `%`, `_` und `\`. Mindestens ein Wort braucht 3 Zeichen, kürzere filtern nur mit. Nie `Contains`, `ToLower().Contains` oder ein `All` über ein Array von Wörtern (wird zu `unnest`, ohne Index).
- Neue Postgres-Extensions in `azure.extensions` in `Database/Extensions.cs` des AppHost eintragen (`DependsOn` behalten), nie im Portal.

## API

Hintergrund und Entscheidungen: [docs/api.md](docs/api.md)

- Endpunkte und Middleware nur in `UseApi` registrieren (`Program.cs` und `ApiHost` der Tests richten die Pipeline nur über `UseApi()` ein, `ApiHost` mappt danach höchstens Test-Endpunkte, nie Steuer-Endpunkte der Simulationsumgebung; die gibt es nur in `SyncSimulationControlApp`, einer eigenen Web-App im Testprojekt ohne `/v1`, ohne Anmeldung und ohne Problem Details, siehe [docs/sync.md](docs/sync.md#simulationsumgebung)), neue Endpunkte in die Gruppe `/v1`, nie direkt auf `application`. Ohne Version bleiben nur `/health` und das OpenAPI-Dokument. `UseExceptionHandler()` bleibt nach `UserTelemetryMiddleware`, sonst fehlt `UserId` an unbehandelten Exceptions. Kein `IExceptionHandler` registrieren, ohne `ExceptionHandlerOptions.SuppressDiagnosticsCallback` anzupassen, sonst fehlt für die Exceptions, die er behandelt, der Log `UnhandledException` samt `UserId`.
- Bis zum ersten Live-Gang alles in `v1` ändern, auch inkompatibel. Danach innerhalb einer Version nur rückwärtskompatibel ändern (neue Endpunkte, neue Felder in Antworten), alles andere bekommt eine neue Version.
- Kein Asp.Versioning einführen, bevor es .NET 11 unterstützt ([#68](https://github.com/Murmli/MurmliV2/issues/68)), und keine Version per Header oder Query.
- Fehler, auf die Clients eigens reagieren, als Problem Details mit `type` `tag:murmli.de,2026:<code>` aus `ProblemTypes`, geschrieben per `TypedResults.Problem` (auch ohne JSON im `Accept`-Header mit Body). Clients reagieren auf `type`, nie auf den bloßen Status.
- Rate-Limits nur im Endpunkt, keine Middleware zum Rate Limiting (`AddRateLimiter`, `UseRateLimiter`); für `/v1/sync` über `SyncRateLimiter` (Anfragen je Gerät und Konto nach dem Abruf des Kontos und vor dem Lesen des Bodys, Kommandos je Konto nach der Prüfung ihrer Zahl), für den Verbindungsaufbau des Live-Kanals `/v1/sync/live` je Konto und Gerät ebenfalls über `SyncRateLimiter`, die Höchstzahl seiner Verbindungen je Konto nur über `LiveConnectionRegistry`, für Einladungen, Vorschau und Beitritt und die übrigen Vorgänge des Teilens über `SharingRateLimiter` (je Konto, nach der Prüfung des Kontos und bei Vorgängen an der Mitgliedschaft der Vorgangs-ID, nie über die Tokens von `/v1/sync`); 429 nur per `RateLimitedProblem` mit `Retry-After`. Partitionsschlüssel aus IDs, die ein Gerät wählt, nur als String, nie als `Guid` oder Tupel daraus ([docs/api.md](docs/api.md#entscheidungen)).
- Keine Middleware zur Antwortkompression (`AddResponseCompression`, `UseResponseCompression`). Komprimiert wird nur in `/v1/sync` und nur eine Antwort, in der mindestens ein Block einen vollständigen Stand hat ([docs/sync.md](docs/sync.md#kompression)); jede andere Antwort bleibt wegen BREACH unkomprimiert, auch der Strom des Live-Kanals (`Content-Encoding: identity`).
- Zahlen im JSON der API nur streng lesen: `ConfigureHttpJsonOptions` in `AddApi()` behält `NumberHandling = JsonNumberHandling.Strict`, eigene `JsonSerializerOptions` eines Endpunkts (wie in `/v1/sync`) setzen es ebenso, nie die Web-Standards mit `AllowReadingFromString` ([docs/api.md](docs/api.md#entscheidungen)).
- Die Grenze für Änderungen des Anzeigenamens je Tag ist kein Rate-Limit: gezählt in `identity.users` unter der Sperre des persönlichen Bereichs, Tag aus dem `TimeProvider`, Antwort 409 `display-name-change-limit-reached`, nie 429 ([docs/api.md](docs/api.md#anzeigename)).
- Jeder neue Endpunkt mit Datenbankzugriff bekommt `DatabaseDisturbanceFilter` (`AddEndpointFilter`), der Störungen der Datenbank mit 503 `service-unavailable` beantwortet; derzeit haben ihn `GET` und `DELETE /v1/users/me`, `PUT /v1/users/me/display-name` und die Endpunkte des Teilens (`/v1/scopes/{scopeId}/invitations…`, `/v1/invitations/preview`, `/v1/invitations/join`, `/v1/scopes/{scopeId}/members/{memberId}`, `/v1/scopes/{scopeId}/leave`, `/v1/scopes/{scopeId}/end-sharing`, `/v1/scopes/{scopeId}/ownership-offer…`), `/v1/sync` behandelt Störungen selbst, `/v1/sync/live` greift nicht auf die Datenbank zu und hat keinen ([docs/api.md](docs/api.md#anzeigename)).
- Das Geheimnis einer Einladung nur im Body von `POST /v1/invitations/preview` und `/join`, nie in Pfad, Query, Logs, Span-Attributen, Metriken oder Meldungen von Exceptions und nie als SQL-Parameter: Die API erzeugt und hasht es in `InvitationLinks` (`Create`, `TryHash`), der Kern bekommt nur den SHA-256. Den Link gibt es nur in der Antwort auf das Erzeugen, das Geheimnis steht im Fragment ([docs/api.md](docs/api.md#teilen)).
- Vorgänge an der Mitgliedschaft (Beitritt, Mitglied entfernen, Verlassen, Teilen beenden, Besitz anbieten, Angebot zurückziehen, Angebot annehmen, Angebot ablehnen) nur mit Vorgangs-ID im Header `Murmli-Operation-Id` (UUID v4, `SharingEndpoints.OperationIdHeader`), nie im Body oder in der Query; der Kern speichert ihr Ergebnis je Konto in `sync.processed_commands`, eine Wiederholung bekommt die erste Antwort. Dieselbe ID nur nach ausgebliebener Antwort oder 5xx, nach jeder 4xx eine neue ([docs/api.md](docs/api.md#teilen)).
- `Sharing:InvitationLinkBaseAddress` nur in `appsettings.Development.json` und `appsettings.azure-<name>.json` des AppHost setzen, nie in `appsettings.json` (eine neue Umgebung erbte sonst die Links von Dev).

## Authentifizierung

Hintergrund und Entscheidungen: [docs/authentication.md](docs/authentication.md)

- Jeder Endpunkt ist nur mit Anmeldung erreichbar (Default- und Fallback-Policy). Ausnahmen per `AllowAnonymous()` nur für `/health`, das OpenAPI-Dokument und für Endpunkte, deren Issue ausdrücklich verlangt, dass sie anonym erreichbar sind, nie aus eigenem Ermessen.
- Die App spricht mit Better Auth nur zum Anmelden, Abmelden und Holen bzw. Erneuern des JWT, alles andere läuft über die API.
- Die API greift nie auf die Tabellen von Better Auth zu (kein EF-Mapping, kein SQL), sie nutzt immer die HTTP-API von `auth`.
- Nutzerdaten hängen an `identity.users.id`, nie an der Better-Auth-ID. Jede neue Art von Nutzerdaten gehört in die Löschung: in Postgres per Fremdschlüssel mit `ON DELETE CASCADE` auf `identity.users`, abgeglichene Datensätze über ihren Bereich (`sync.scopes.owner_account_id`); Ausnahme `sync.member_entries.account_id` mit `SET NULL` ([#131](https://github.com/Murmli/MurmliV2/issues/131)): Der Anzeigename bleibt im ehemaligen Eintrag fremder Bereiche, solange ein Datensatz darauf verweist; außerhalb von Postgres ausdrücklich in `UserRegistry.CompleteDeletionAsync` vor dem Aufruf von `auth`. Ausgenommen sind Telemetrie mit der eigenen Id, die mit ihrer Aufbewahrungsfrist ausläuft, und die Zähler der Rate-Limits sowie die gemerkten Konten aus `gone` des Live-Kanals im Speicher der API, die von selbst verfallen; die Verbindungen des Live-Kanals beendet die Meldung `gone` der Markierung, verpasst eine Instanz sie, enden sie spätestens mit ihrer Höchstdauer.
- Konto löschen nur in der Reihenfolge aus [docs/authentication.md](docs/authentication.md#konto-löschen): Löschvermerk, Markierung `identity.users.deletion_started_at` per `SyncAccountLifecycle.MarkDeletingAsync` (unter der Sperre des persönlichen Bereichs), eigene Bereiche per `SyncAccountLifecycle.DeleteOwnedScopesAsync`, danach fremde Mitgliedschaften per `SyncAccountLifecycle.EndMembershipsAsync`, `auth`, erst danach ein neuer Löschvermerk und die Zeile in `identity.users`. Für ein markiertes Konto antwortet `GET /v1/users/me` nie mit 200 und legt nie ein Konto an: `UserRegistry.CompleteDeletionAsync`, dann 401.
- Den Anzeigenamen hält nur `identity.users.display_name`, nie aus `auth`, Apple oder Google übernommen. Schreiben dürfen ihn nur `UserRegistry` (Zufallsname beim Anlegen) und `SyncAccountLifecycle` (`EnsureDisplayNameAsync`, für Konten ohne Namen aufgerufen von `UserTelemetryMiddleware` über `UserRegistry.AssignDisplayNameAsync`, und `ChangeDisplayNameAsync`, aufgerufen von `PUT /v1/users/me/display-name` mit einem Namen, den `DisplayNames.TryNormalize` geprüft und normalisiert hat), Tests leeren ihn nur über `DatabaseAdministration.ClearDisplayNameAsync`. Den Datensatz `accountProfile` schreibt nur der Kern über den einen `ISyncAccountNameContributor` ([docs/sync.md](docs/sync.md#anzeigename-des-kontos)).
- `sub`, E-Mail und Token nie selbst loggen und nie in Span-Attribute schreiben. Den Nutzer kennzeichnet in der Telemetrie nur die eigene Id, immer unter `UserId` (`LogProperties.UserId`), nie unter `enduser.id`.
- `BETTER_AUTH_SECRET` kommt nur über den Secret-Parameter `better-auth-secret` und wird nie geändert, Rotation nur über `BETTER_AUTH_SECRETS`.
- `session.expiresIn` in `src/auth/src/authentication/auth.ts` bleibt 30 Tage, die App verlässt sich darauf (Hinweis beim Abmelden ohne Verbindung).
- `jwks.keyPairConfig.alg` bleibt ES256, `user.deleteUser` von Better Auth bleibt aus.
- `@better-auth/core` bleibt auf derselben Version wie `better-auth`.
- Was `auth` zur Laufzeit importiert, gehört in `dependencies`, das Image enthält keine `devDependencies`. `--omit=dev` nur im Publish-Mode setzen (`AddAuth()`), im Run-Mode entfernte Aspires Installer sonst Biome und tsc aus `src/auth/node_modules`.
- `OpenApi:Enabled` nur in `appsettings.Development.json` und `appsettings.azure-dev.json` des AppHost setzen, sonst ist das OpenAPI-Dokument in weiteren Umgebungen ohne Anmeldung erreichbar.
- `Apple:BundleIdentifier`, `Apple:TeamId`, `Android:ApplicationId`, `Android:CertificateFingerprints` und `Google:WebClientId` nur in `appsettings.Development.json` und `appsettings.azure-<name>.json` des AppHost setzen, nie in `appsettings.json` (eine neue Umgebung erbte sonst die Werte von Dev).
- Sign in with Apple und Google nur über das ID-Token (`POST /api/auth/sign-in/social` mit `idToken`), ohne Client Secret, ohne Scopes bei Apple. In `auth` `mapProfileToUser` behalten: Platzhalter-E-Mail für beide, bei Google zusätzlich leerer Name und kein Bild (ohne Platzhalter lehnt Better Auth jede Anmeldung mit Apple ab, mit `profile.email` oder ohne die Google-Felder speicherte es Adressen, Namen und Bilder). Ebenso die `databaseHooks` für `account` behalten, die `idToken` auf `NULL` setzen.
- Tests stellen eigene Tokens aus (`TestTokens`) und ersetzen `auth` durch `AuthServiceHttpMessageHandler`; die Lasttests geben der API im Container nur eine nie aufgerufene Adresse für `auth` und löschen deshalb kein Konto ([docs/sync.md](docs/sync.md#lasttests)). Echte Tokens nur im End-to-End-Test `AuthenticationTests` gegen das lokal gestartete `auth`, kein Test spricht mit Azure.
- `TokenValidationParameters` im Code nie ersetzen, die Werte kommen aus der Bindung von `Authentication:Schemes:Bearer`.

## Telemetrie

Hintergrund und Entscheidungen: [docs/telemetry.md](docs/telemetry.md)

- Jeder .NET-Host ruft `builder.AddTelemetry()` nach dem Hinzufügen aller Konfigurationsquellen und vor `Build()` auf (es liest `Telemetry:RecordSensitiveData` beim Aufruf), jede App-Ressource im AppHost bekommt `.WithTelemetry(applicationInsights)`, außer `website` (nginx ohne Telemetrie).
- Application Insights und die tägliche Obergrenze des Workspaces nur über `AddApplicationInsights` in `ApplicationInsights/Extensions.cs` des AppHost, den Wert der Obergrenze pro Umgebung nur in `appsettings.azure-<name>.json` (`LogAnalytics:DailyQuotaGb`). Der AppHost fügt Application Insights nur im Publish-Mode hinzu, nie im Run-Mode, sonst provisioniert Aspire es bei `aspire run` und `dotnet test` in Azure.
- Eigene `ActivitySource`s und `Meter` heißen `Murmli.*`, Meter nur über `IMeterFactory` (`SyncTelemetry` im Kern, `ApiTelemetry` in der API). Namen von Instrumenten und Tag-Schlüssel im Stil von OpenTelemetry (`murmli.<bereich>.<name>`, klein mit Punkten und Unterstrichen), Span-Attribute und Log-Properties in PascalCase aus `LogProperties`.
- Werte von Metrik-Tags nur aus festen Mengen des Servers (Status, Gründe, Ursachen, Namen registrierter Datentypen und Beiträge, sonst `unknown`), nie Strings aus einer Anfrage, nie Ids, nie `UserId`.
- Tests in `Murmli.Backend.Api.Tests`, die Metriken auswerten oder Spans ohne Filter auf den eigenen Host zählen bzw. erwarten, laufen in `[Collection<TelemetryCollection>]` (ohne Parallelität): Meter- und Span-Listener sind prozessweit ([docs/telemetry.md](docs/telemetry.md#tests)).
- Auswertungen und Alarme zur Dauer von Anfragen lassen `GET /v1/sync/live` aus (ein Request dauert so lange wie die Verbindung), der Endpunkt behält `DisableHttpMetrics` ([docs/telemetry.md](docs/telemetry.md#live-kanal)).
- Keine Gesundheitsdaten in Logs, Span-Attributen, Span-Namen oder URLs.
- SQL-Werte nur als Parameter, nie in SQL einsetzen (kein `FromSqlRaw` mit zusammengesetztem SQL).
- Sensible Daten (LLM-Inhalte, SQL-Parameterwerte) nur über `Telemetry:RecordSensitiveData` (`IConfiguration.RecordsSensitiveData()`), nie fest im Code.
- Kein `ConfigureHttpClientDefaults` mit Resilience-Handlern.
- Hosts, die außerhalb von `RunAsync()` arbeiten (Job-Hosts, die API mit der Migration beim Start), entsorgen den Host selbst (`using var host` bzw. `await using var app`), sonst geht die zuletzt gepufferte Telemetrie verloren.
- Den Sampler nur in `AddTelemetry()` setzen und nach allen Exportern registrieren, er verwirft `/health` samt Kind-Spans.
- `auth` startet die Telemetrie in `src/auth/src/infrastructure/telemetry.ts`, `src/auth/src/main.ts` lädt sie vor allen anderen Modulen. Die OpenTelemetry-Pakete in `src/auth` bleiben auf der SDK-2.x-Linie, bis `@azure/monitor-opentelemetry-exporter` SDK 3.x unterstützt.
- `fetch`-Spans von `auth` bleiben ohne Query: Der `startSpanHook` in `telemetry.ts` bleibt und darf nie werfen, sonst steht die volle URL im Span. Header nie als Span-Attribute aufnehmen (`headersToSpanAttributes`).

## Produktimport

Hintergrund und Entscheidungen: [docs/product-import.md](docs/product-import.md), vor Änderungen an Reader, Mapper, Download oder Abgleich lesen.

- Den vollen Export nie lesen: AppHost nur mit `ProductImport__ProductLimit=100` am Startbefehl starten (nie global setzen), dann `aspire resource product-import start`.
- Nach dem Start in der Logzeile `Starting the product import run … with the product limit 100` das Limit prüfen, fehlt es, die Ressource sofort stoppen.
- In Tests den Export als Inline-Fixture über einen `HttpMessageHandler`-Stub liefern.
- Nährwerte nur aus `value` lesen, nie aus `value_computed`, und nur bei `preparation` `as_sold`.

## Abgleich

Hintergrund und Entscheidungen: [docs/sync.md](docs/sync.md)

- Abgeglichene Tabellen (`sync.scopes`, `sync.member_entries`, `sync.tombstones`, `sync.processed_commands` und jede Tabelle eines Datentyps), `sync.invitations` und `sync.departures` ändert nur `Murmli.Backend.Sync` (`SyncProcessor`, `SyncServerWriter`, `SyncAccountLifecycle`, `SyncMembership`, `SyncCleanupRunner`). Einzige Ausnahme: per `ON DELETE CASCADE` ganze Bereiche löschen (Wurzel-Datensatz, Kontolöschung) sowie die `sync.processed_commands` und `sync.departures` eines Kontos über `identity.users`, und `sync.member_entries.account_id` per `ON DELETE SET NULL` ([#131](https://github.com/Murmli/MurmliV2/issues/131)). Kein `SaveChanges`, kein `ExecuteUpdate`/`ExecuteDelete`, kein eigenes SQL und keine Löschweitergabe zwischen Datensätzen daran vorbei. Einzelne Datensätze eines Datentyps, die die API selbst ändert, schreibt sie über `SyncServerWriter`, bei einer Wiederholung mit derselben Kommando-ID. Tests legen abgeglichene Daten nur über `/v1/sync`, die Endpunkte des Teilens oder `SyncServerWriter` an. Mitgliedschaften legen Tests nur über die Endpunkte des Teilens an (Mitglieder per `SharingSteps.AddMemberAsync`, ehemalige Einträge per `SharingSteps.AddFormerMemberAsync`, Verlassen, Entfernen und Teilen beenden per `SharingRequests`). Ausnahmen nur in `DatabaseAdministration`: Mitgliedseinträge mit einer Rolle, die kein Vorgang erzeugt (`readOnly`), per `SetMemberRoleAsync` samt Erhöhung der Version ihres Bereichs, außerdem als Buchhaltung die Untergrenze eines Bereichs (`sync.scopes.tombstone_floor`) und für die Steuer-App der Simulationsumgebung Schnappschuss und Zurücksetzen der ganzen Datenbank (`CreateSnapshotAsync`, `RestoreSnapshotAsync`); `CreateSnapshotAsync` sperrt vor dem Beenden der Verbindungen neue (`ALLOW_CONNECTIONS false`) und hebt die Sperre in einem `finally` auf, sonst meldet sich das Mithören vor `CREATE DATABASE … TEMPLATE` wieder an.
- `sync.database_identity` ändert nur ein Mensch nach dem Einspielen einer Sicherung sowie die Tests (`DatabaseAdministration`, auch nach jedem Zurücksetzen über die Steuer-App der Simulationsumgebung).
- Jede Änderung an einem Datensatz eines Datentyps, seiner Löschmarkierung oder einem Mitgliedseintrag erhöht die Version ihres Bereichs unter dessen Zeilensperre in derselben Transaktion. Ausnahme: `SyncCleanupRunner` entfernt abgelaufene Löschmarkierungen ohne neue Version und hebt dafür in derselben Transaktion die Untergrenze des Bereichs (`sync.scopes.tombstone_floor`) an, nie in einer eigenen.
- Jede Einheit, die die Version eines Bereichs erhöht oder einen Bereich löscht, meldet die betroffenen Konten nur über `SyncLiveNotifications` in derselben Transaktion, vor ihrem letzten Schreiben ([docs/sync.md](docs/sync.md#betroffene-konten)); eine neue Einheit dieser Art kommt in die Tabelle dort. Meldungen tragen nur Konto-IDs und die Geräte-ID, nie Inhalte; eigener Code loggt sie nie (als Parameter von `pg_notify` stehen sie nur unter `Telemetry:RecordSensitiveData` in den EF-Core-Command-Logs, [docs/telemetry.md](docs/telemetry.md#sensible-daten)).
- Aufräumen des Abgleichs (abgelaufene Löschmarkierungen, Kommando-IDs und Einladungen, ehemalige Mitgliedseinträge ohne Verweis, fachliches Aufräumen der Datentypen, Abschluss hängengebliebener Kontolöschungen per `StaleAccountDeletionContributor`, Übernahme abweichender Anzeigenamen in aktive Mitgliedseinträge) nur in `SyncCleanupRunner`, gestartet vom Hintergrunddienst `SyncCleanupService` der API, nie in einem eigenen Job. Das Entfernen ehemaliger Mitgliedseinträge und die Übernahme der Namen laufen als feste Schritte des Kerns nach allen Beiträgen und überspringen einen Bereich bzw. Eintrag, dessen Sperren nicht rechtzeitig frei werden (`IsLockTimeout()`), bis zum nächsten Lauf. Ein Datentyp hängt fachliches Aufräumen nur als `ISyncCleanupContributor` per `AddSyncCleanupContributor<T>()` ein, mit einem `Name` in snake_case, der unter den Beiträgen eindeutig ist und weder `tombstones`, `processed_commands`, `former_member_entries` noch `invitations` lautet (Tag von `murmli.sync.cleanup.removed`). `ApiHost` setzt `Sync:Cleanup:Enabled=false`, Tests starten `SyncCleanupRunner.RunAsync` über `ApiHost.Services`, die Simulationsumgebung über `POST /cleanup` der Steuer-App.
- Was jedes neue Konto beim ersten Abgleich bekommt (etwa die erste Einkaufsliste), nur als `ISyncAccountBootstrapContributor` per `AddSyncAccountBootstrapContributor<T>()`. Er läuft nur in der Transaktion, die den persönlichen Bereich anlegt; Konten, deren persönlicher Bereich schon besteht (die schon abgeglichen haben), bekommen nichts von ihm und brauchen einen eigenen Weg ([docs/sync.md](docs/sync.md#erster-abgleich-eines-kontos)). Ausnahme: Den Datensatz `accountProfile` schreibt der Kern in derselben Transaktion selbst, über den einen `ISyncAccountNameContributor`, mit dem Namen, den er nach dem Anlegen liest.
- Sperren immer erst auf den persönlichen Bereich, dann auf genau einen weiteren Bereich. Vorgänge über mehrere Bereiche je Bereich in einer eigenen Transaktion. Ausnahme ist die Transaktion, die den persönlichen Bereich anlegt: Sie schreibt auch die Kommandos der Beiträge zum ersten Abgleich, die deshalb nur in den persönlichen Bereich und in Bereiche schreiben, die sie selbst anlegen. Was den neuesten Stand braucht, liest eine eigene Anweisung nach der Sperre.
- Eigene Transaktionen nur als Einheit der Execution Strategy, je Kommando eine (nur das Anlegen des persönlichen Bereichs beim ersten Abgleich eines Kontos, durch ein vorheriges `PUT /v1/users/me/display-name` oder durch einen vorherigen Beitritt per `POST /v1/invitations/join` läuft mit den Kommandos der Beiträge zum ersten Abgleich und dem Kommando des Profils des Kontos zusammen in einer), beim Aufräumen je Bereich (Löschmarkierungen, ehemalige Mitgliedseinträge), je Portion verarbeiteter Kommandos, je Portion abgelaufener Einladungen und je Mitgliedseintrag mit abweichendem Namen eine, bei der Kontolöschung für die Markierung, je eigenem Bereich, für das Lesen der fremden Mitgliedschaften und je fremdem Bereich eine, bei Vergabe und Änderung des Anzeigenamens je eine und für seine Übernahme in die Mitgliedseinträge je Bereich eine, bei Erzeugen und Widerrufen einer Einladung, beim Beitritt, beim Entfernen eines Mitglieds, beim Verlassen, beim Beenden des Teilens und beim Anbieten, Zurückziehen, Annehmen und Ablehnen des Besitzes je eine, schreibend in READ COMMITTED, der Lesepfad in REPEATABLE READ.
- Einheiten des Kerns lesen ohne Tracking (`AsTracking()` nur für den gesperrten Bereich und den Zieldatensatz), leeren den Change Tracker zu Beginn jedes Versuchs, laufen mit `AutoSavepointsEnabled = false` und löschen Wurzeln per `ExecuteDeleteAsync` auf `sync.scopes`, nie per `Remove`. Datenbank-Exceptions fangen sie nie, ohne sie weiterzuwerfen: Ohne Savepoints rollt `CommitAsync` nach einem gescheiterten `SaveChanges` sonst still alles zurück.
- Eigener Code schreibt nie Feldwerte abgeglichener Datensätze, Anzeigenamen, das Token des Abgleichs oder Bodys in Logs, Span-Attribute, Metrik-Tags oder Meldungen von Exceptions; Ids nur in Logs und Span-Attribute. SQL-Parameterwerte erscheinen nur unter `Telemetry:RecordSensitiveData` (Dev-Ausnahme aus [#138](https://github.com/Murmli/MurmliV2/issues/138)).
- Zeiten des Abgleichs nur aus dem injizierten `TimeProvider`, auf Millisekunden gekürzt, nie `now()` oder `DateTime.UtcNow`. Zeitgrenzen des Betriebs (Budget, Frist, die Zeitgrenze des Aufräum-Laufs, die Fenster und der Eimer der Rate-Limits, die `System.Threading.RateLimiting` ohne `TimeProvider` misst, Lebenszeichen, Höchstdauer, Streuung, Fenster und das Zusammenfassen der Anstöße des Live-Kanals, Selbstprüfung, Wartezeiten und das Merken der Konten aus `gone` des Mithörens) laufen in Echtzeit; Zeitplan und Lease des Aufräumens folgen dem `TimeProvider`.
- Jede Tabelle eines Datentyps hat `id`, `scope_id` mit Fremdschlüssel `ON DELETE CASCADE` auf `sync.scopes`, `version` mit Index `(scope_id, version)` und je Feldgruppe `<gruppe>_changed_at`. Ihre Entität erbt von `SyncRecord`, das selbst nie gemappt wird (kein `Entity<SyncRecord>()`, kein `DbSet`, keine Navigation dieses Typs); Konfigurationen in `Murmli.Backend.Data` mappen dessen Spalten mit `MapSyncRecord` (intern, die künstlichen Datentypen der Tests schreiben das Mapping aus). Verweise auf Personen zeigen auf `sync.member_entries` mit `DeleteBehavior.ClientNoAction`; jeder solche Fremdschlüssel gehört zu einem als `MemberReference` deklarierten Feld des Servers, auch ohne Versand an Geräte (prüft der Start), und jeder Verweis hält einen ehemaligen Mitgliedseintrag am Leben. Die Tabelle eines Wurzel- oder Einzel-Datentyps (`ScopeRoot`, `SingletonInScope`) hat `CHECK (scope_id = id)`. Einen Datentyp nur nach [docs/sync.md](docs/sync.md#datentyp-anbinden) anbinden, samt Fällen in Unterordnern je Thema unter `src/sync-cases/<bereich>/` (Dateien direkt im Ordner eines Bereichs liest der Test nicht); einen neuen Ordner dort auch in die Ordner aufnehmen, die `SyncEndpointsCaseCollectionTests` liest.
- Wurzel-Datentypen deklarieren `ScopeRoot(maximumOwnedScopesPerAccount, maximumMembersPerScope)` und `ScopeLabel(…)` (Bezeichnung des Bereichs in der Vorschau einer Einladung), andere Datentypen kein `ScopeLabel`; der Start prüft beides ([docs/sync.md](docs/sync.md#datentypen)).
- Ein Datentyp, den nur der Server schreibt, deklariert `WrittenOnlyByServer()`.
- Feste Schlüssel eines Datentyps der API (`Key`, `NullableKey`, `KeyList`) stehen in einer statischen Klasse und einer Datei direkt unter `src/sync-cases/<bereich>/` (etwa `ShoppingCatalog` und `shopping/catalog.json`, `AccountSettingsCatalog` und `account/settings.json`); beide nur gemeinsam ändern. In der App spiegeln `MarketCategory` und `MeasurementUnit` (`features/shopping_list/models/categories/` und `models/items/`) `shopping/catalog.json` und ändern sich nur zusammen mit ihr (geprüft von `catalog_parity_test.dart`). Bis zum ersten Live-Gang dürfen Schlüssel sich ändern (Regel unter „API“), Daten mit alten Schlüsseln in Dev setzt dann ein Mensch zurück: die Datenbank `murmli` nur über Azure löschen und neu anlegen (nie per `CREATE DATABASE` mit eigener Rolle, sonst darf `backend-identity` keine Schemas anlegen) und danach `api` und `auth` neu starten (beide migrieren nur beim Start, jedes Konto beginnt neu) oder die betroffenen Konten löschen ([docs/sync.md](docs/sync.md#einkaufsliste)), nie Zeilen abgeglichener Tabellen direkt ändern oder löschen (umginge die Versionen, Geräte behielten den alten Stand). Nach dem ersten Live-Gang Schlüssel nur hinzufügen, nie umbenennen oder entfernen (Geräte speichern sie). Die künstlichen Datentypen der Tests nennen ihre Schlüssel direkt in `Define`.
- Bestehende Mitgliedseinträge ändern nur `SyncMembership`, `SyncAccountLifecycle` (Namen, Kontolöschung) und `SyncCleanupRunner`, nach allen Prüfungen ihrer Einheit per `ExecuteUpdate`/`ExecuteDelete` (ein offenes Angebot des Besitzes erst beenden, dann ein neues setzen; beim Annehmen erst den bisherigen Besitzer zum Mitglied machen, dann den Empfänger zum Besitzer), nie über getrackte Einträge; neue legen nur das Anlegen eines Wurzel-Datensatzes (Eintrag des Besitzers) und der Beitritt an. Einen ehemaligen Eintrag löscht der Kern nur, wenn unter der Sperre seines Bereichs kein Datensatz auf ihn verweist (`SyncMemberEntries`).
- `removedByOwnAccount` kommt nur aus angewendeten Löschungen eines Wurzel-Datensatzes durch das Konto (`sync.processed_commands`) und aus `sync.departures`. Eine Zeile dort schreibt nur das Verlassen und löscht nur der Beitritt des Kontos in den Bereich (sonst nur die Kontolöschung per `ON DELETE CASCADE`); einen Fremdschlüssel auf den Bereich bekommt sie nie ([docs/sync.md](docs/sync.md#ende-einer-mitgliedschaft)).
- Antworten des Abgleichs enthalten nie Konto-IDs; Datensätze nennen Personen nur über Mitglieds-IDs, die der Server setzt (Füllungen aus `SyncServerFill` oder `Evaluate` mit `ActingMemberId`), nie über Werte vom Gerät.
- `ownershipOffered` in `members` ist nur für Besitzer und Empfänger `true` (`SyncChangeReader`), alle übrigen Mitglieder sehen an jedem Eintrag `false`. Ein offenes Angebot des Besitzes belegt beim Besitzer einen Platz der Grenze fremder Bereiche, gezählt wie beim Beitritt unter der Sperre seines persönlichen Bereichs ([docs/sync.md](docs/sync.md#besitzwechsel)).
- Gespeicherte Gründe, Ursachen, Arten und Rollen als Text lesen, nie mit `Get`.
- Die drei Fehler der Gegenprobe ([docs/sync.md](docs/sync.md#gegenprobe)) nur lokal einbauen, nie committen.
- Regeln zur Schreibberechtigung ([Murmli/BackOffice#17](https://github.com/Murmli/BackOffice/issues/17)) und Messwerte (Lasttests, Simulation, Kapazität, [Murmli/BackOffice#18](https://github.com/Murmli/BackOffice/issues/18)) gehören ins BackOffice, nie in dieses Repo, auch nicht in Kommentare, Tests oder committete Testausgaben; die Lasttests geben Messwerte nur auf der Konsole aus und prüfen keine Schwellen ([docs/sync.md](docs/sync.md#lasttests)).

## App

Hintergrund und Entscheidungen: [docs/app.md](docs/app.md)

- Die App nur per `fvm flutter run` bzw. `fvm flutter build` starten und bauen, Flavor per `--flavor` (ohne gilt `development`), nie über das Xcode-Scheme `Runner`.
- Flavor- und Build-Modus-abhängiges Verhalten nur über `flavorProvider` bzw. `debugBuildProvider` (`src/app/lib/app/core/build_mode/debug_build_provider.dart`), nie `appFlavor` oder `kDebugMode` direkt lesen (Compile-Zeit-Konstanten, in Tests nicht überschreibbar).
- Flavor-Namen klein und ohne `-`. Ein neuer Flavor braucht einen gleichnamigen Wert im Enum `Flavor` (`src/app/lib/app/core/flavor/flavor.dart`) samt Fällen in `AppEndpoints.of`, im DSN-Switch von `CrashReporting` (`src/app/lib/app/core/crash_reporting/crash_reporting_provider.dart`), im Flavor-Switch von `SignInOptions` (`src/app/lib/app/features/onboarding/widgets/sign_in_options.dart`) und im Switch der Google-`serverClientId` (`_googleServerClientIdOf` in `src/app/lib/app/core/authentication/signed_in_account_provider.dart`), einen Eintrag in `productFlavors` (`android/app/build.gradle.kts`) mit `manifestPlaceholders["appLabel"]` (und `applicationIdSuffix`, wenn er eine andere ID als `de.murmli.app` braucht), die iOS-Configurations `Debug-`, `Release-` und `Profile-<flavor>` als Kopien von `Debug`, `Release` und `Profile`, die im Target `Runner` jeweils `PRODUCT_BUNDLE_IDENTIFIER` und `APP_DISPLAY_NAME` setzen, ein geteiltes Scheme `<flavor>` als Kopie von `Runner.xcscheme` mit diesen Configurations und einen Eintrag unter `flavors` in `src/app/flutter_adaptive_studio.yaml` samt `generate --flavor <flavor>` ([docs/app.md](docs/app.md#icons-und-splash)). Baut die CI den Flavor, braucht er zusätzlich einen Eintrag in der Signing-Map von `prepare_signing` in `src/app/fastlane/Fastfile` sowie eine App ID im Developer-Portal mit der Capability „Sign In with Apple“ als eigene primäre App ID, einen App-Eintrag in App Store Connect und eine App in der Play Console samt der Berechtigung „Release apps to testing tracks“ für den Service-Account `google-play-upload` sowie im Google-Cloud-Projekt der Umgebung Android-Clients für seine ID mit den SHA-1 aller App-Signaturschlüssel (auch der früheren) und des Upload-Schlüssels ([docs/authentication.md](docs/authentication.md#sign-in-with-google)) (nur ein Mensch).
- Launcher-Icons und Splash nur per `flutter_adaptive_studio` (dev_dependency mit fester Version, `fvm dart run flutter_adaptive_studio`, [docs/app.md](docs/app.md#icons-und-splash)) aus `src/app/flutter_adaptive_studio.yaml` neu erzeugen, die Ausgabe unter `android/` und `ios/` nie von Hand ändern. Danach `lib/fas_splash.g.dart` und `ios/Runner.xcodeproj/project.pbxproj.bak` löschen. Flavor-Einträge behalten `play_store: false` und `splash: null` (unter `android` und `ios`), die Basis `round: false`.
- Keine Klartext-Ausnahmen in App Transport Security oder der Network Security Config, solange lokaler Verkehr nur über `dart:io` läuft.
- Requests an die eigene API nur über `apiClientProvider` (`src/app/lib/app/core/api/api_client_provider.dart`) und mit Pfad ab `/` (`/v1/...`), nie mit voller URL, Requests an `auth` nur über `authClientProvider` (`src/app/lib/app/core/authentication/auth_client_provider.dart`) ohne die Interceptors der API. Code, der nur Requests an die eigene API betreffen darf (etwa Token oder `traceparent`), vergleicht die `origin` von `RequestOptions.uri` mit der von `appEndpointsProvider` und verlässt sich nicht auf die Instanz. Den `Authorization`-Header setzt nur `AccessTokenInterceptor` in `apiClientProvider`, Aufrufer nie selbst.
- Fehlgeschlagene Requests an die eigene API meldet `apiClientProvider` selbst (Log mit Trace-ID, Fehlerdialog mit der Trace-ID als Support-Code), Aufrufer zeigen dafür keinen eigenen Dialog. Request-Logs nie mit Body, Headern oder Query, deshalb kein `talker_dio_logger`. Interceptors, die Fehler selbst behandeln (etwa die Token-Erneuerung), kommen in `apiClientProvider` zwischen `ApiTraceInterceptor` und die Meldung an `failedApiRequestTraceIdProvider`. Ausnahme sind Requests mit `extra: {unreportedFailureKey: true}` (`api_client_provider.dart`), etwa der Abgleich: Sie bekommen keinen Fehlerdialog, geloggt werden sie trotzdem.
- Jede neue Art von Daten auf dem Gerät gehört in die Löschung des Kontos (`AccountActions.delete` in `src/app/lib/app/features/settings/providers/account_actions_provider.dart`): Neue Schlüssel in `PreferenceKeys.all` entfernt sie automatisch, außer Sprache, Fehlerberichte und Installationsmarke (`_preferenceKeysKeptAfterDeletion`), die das Gerät behält; Provider, die solche Werte zwischenspeichern, invalidiert sie ausdrücklich.
- Sprache und Fehlerberichte ändert die Oberfläche nur über `AccountSettingsSync` (`setLanguage`, `setSendErrorReports`, `src/app/lib/app/features/settings/providers/account_settings_sync_provider.dart`); `SelectedAppLanguage.select` und `CrashReporting.setEnabled` ruft nur es auf. Die Einstellungen des Kontos schreibt nur `AccountSettingsRepository` über `SyncCore.write` ([docs/sync.md](docs/sync.md#einstellungen-in-der-app)).
- Zeitabhängige Logik der App liest die Zeit nur über `appClockProvider`, nie `DateTime.now()` (der Provider heißt nicht `clockProvider`, sonst verdeckt die generierte Funktion `clock` den Getter aus `package:clock`). Zufall der Steuerung des Abgleichs (Streuung der Wartezeiten) kommt nur aus `syncRandomProvider` (`src/app/lib/app/core/sync/sync_random_provider.dart`), nie aus einem eigenen `Random()`.
- Ob die App im Vordergrund ist, liest Logik nur aus `appForegroundProvider` (`src/app/lib/app/core/lifecycle/app_foreground_provider.dart`), nie über einen eigenen `AppLifecycleListener` oder `WidgetsBindingObserver`; Ausnahme: `ApiErrorDialogListener` prüft die Sichtbarkeit beim Anzeigen direkt. Den Netzstatus nur aus `networkAvailableProvider` (`src/app/lib/app/core/network/network_available_provider.dart`), nie direkt aus `connectivity_plus`, und nur als Hinweis: Kein Request wartet auf ihn oder unterbleibt seinetwegen ([docs/app.md](docs/app.md#lebenszyklus-und-netz)). Tests überschreiben beide Provider, nie über Plattform-Channels. Die Zeit zum Reagieren des Systems (Bedienungshilfen) nur aus `accessibilityActionTimeoutProvider` (`src/app/lib/app/core/accessibility/accessibility_action_timeout_provider.dart`), nie `accessibleNavigation` als Zeichen für einen Screenreader auf Android.
- Die lokale Datenbank nur über `appDatabaseProvider` (`src/app/lib/app/core/database/app_database_provider.dart`). Die Datei bleibt im Ordner `local-data` des Application-Support-Verzeichnisses und dieser von den Sicherungen des Systems ausgenommen (Android-Regeln in `res/xml/`, iOS-Channel `de.murmli.app/backup`).
- Tabellen nur unter `src/app/lib/app/core/database/tables/` und nur mit neuer `schemaVersion`, einem Step aus `fvm dart run drift_dev make-migrations`, einem Test des Steps mit Daten und dem committeten Dump ändern ([docs/app.md](docs/app.md#schema-versionen)), Dumps und Ausgabe des Generators nie von Hand. `sync_commands` nie ändern oder löschen, ohne die wartenden Kommandos zu übernehmen. Lokale Daten löscht nur der Sync-Kern (`SyncLocalData.wipe` in `src/app/lib/app/core/sync/sync_local_data.dart`, über `SyncCore.adoptAccount`), er leert jede neue Tabelle über `allTables` mit, ohne Ausnahme; nur `local_state_generation` in `sync_states` überdauert, erhöht.
- Abgeglichene Tabellen der App nur über `SyncCore.write` (`src/app/lib/app/core/sync/sync_core.dart`) schreiben, beim Zurücknehmen gehaltener Kommandos auch über `SyncCore.withdraw` (es schreibt die lokalen Werte von vorher ohne Kommando zurück), einen Datentyp nur per `SyncDataType` und `syncDataTypesProvider` anbinden ([docs/sync.md](docs/sync.md#datentyp-in-der-app-anbinden)). Die lokale Tabelle `shopping_list_item_recipes` (Rezept-Verknüpfung eines Artikels) geht nie durch den Sync-Kern und nie zum Server. Änderungen des Nutzers an den Tabellen der Liste schreiben nur die Repositories unter `src/app/lib/app/features/shopping_list/data/`, jede Aktion des Nutzers in einem `SyncCore.write` (das Zurücknehmen in einem `SyncCore.withdraw`), umhüllt von `withShoppingListLimits` (Grenzverletzungen als `ShoppingListLimitExceededException`, die nur die Art der Grenze trägt, `SyncNotReadyException` geht durch).
- Kommandos halten und zurücknehmen nur über `SyncCore.write(…, hold:)`, `SyncCore.extendHold` (schiebt das Ende der gehaltenen Kommandos ohne Schreiben) und `SyncCore.withdraw`, nie über eigene Zeitgeber, verzögerte Schreibaktionen oder Zugriffe auf `sync_commands`. Gehalten wird nur, was die Oberfläche mit „Rückgängig“ zurücknehmen kann (derzeit Abhaken aus der Liste und Löschen mit Snackbar), Dauern nur in `src/app/lib/app/features/shopping_list/models/writing/shopping_write_holds.dart`; scheitert `withdraw`, nimmt der Aufrufer den Weg mit neuem Kommando ([docs/sync.md](docs/sync.md#halten-und-zurücknehmen)).
- Schreibaktionen der Liste (`ShoppingListActions`, `ShoppingItemActions`, `ShoppingCategoryOrderActions`, `OpenedShoppingList.createList` und `deleteList`, `ShoppingItemEntry.submit`) liefern ein `ShoppingWriteResult` (`src/app/lib/app/features/shopping_list/models/writing/shopping_write_result.dart`) und fangen die erwarteten Fehler nur in `guardShoppingWrite` (`src/app/lib/app/features/shopping_list/providers/shopping_write_guard.dart`), Views fangen sie nie; `ShoppingListNotOwnedException` geht durch, weil die Oberfläche das Löschen nur für eigene Listen anbietet. `ShoppingListLimit` liegt in `src/app/lib/app/features/shopping_list/models/writing/shopping_list_limit.dart`. Das Ergebnis erreicht den Nutzer nur über `showShoppingWriteResult` (`src/app/lib/app/features/shopping_list/widgets/feedback/show_shopping_write_result.dart`) mit den Texten aus `shoppingWriteMessage` (`src/app/lib/app/features/shopping_list/views/feedback/shopping_write_message.dart`), nie über eine eigene Meldung oder einen Dialog; einzige weitere Meldung ist die Snackbar „Rückgängig“ nach dem Löschen eines einzelnen Artikels und nach „Abgehakte entfernen“ im Optionsmenü und im Hinweis „Alles erledigt“, die nur `deleteShoppingItemWithUndo` bzw. `removeCheckedItemsWithUndo` (beide in `src/app/lib/app/features/shopping_list/widgets/feedback/show_deletion_undo.dart`, mit gemeinsamer `DeletionUndoQueue`) zeigen ([docs/app.md](docs/app.md#einkaufsliste)).
- Die geöffnete Liste, den Hinweis auf eine von außen verschwundene Liste sowie Anlegen und Löschen von Listen verwaltet nur `OpenedShoppingList` (`src/app/lib/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart`), nie eine View oder ein anderer Provider.
- Freitext geht nur durch `ShoppingItemEntry` (`src/app/lib/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart`): eine serielle Warteschlange in der Reihenfolge der Eingabe, der Parser (`ShoppingItemParser` über `shoppingItemParserProvider`) läuft vor dem Repository und nie innerhalb von `SyncCore.write`, scheitert er oder liefert nichts, wird der Text ein Artikel in „Verschiedenes“, der Text steht nie im Log. Den Sprachcode für Parser und `addItems` liefert nur `effectiveLanguageCodeProvider` (`src/app/lib/app/core/localization/effective_language_code_provider.dart`), nie `LocaleSettings` im Feature.
- `POST /v1/sync` sendet nur `SyncCore`, direkt über die Dio-Instanz von `apiClientProvider` mit `unreportedFailureKey` und den Modellen aus `src/app/lib/app/core/sync/protocol/` (dart_mappable, Felder des Rahmens mit `StrictJsonType`). `SyncCore.runRound` ruft nur `SyncScheduler` auf (`src/app/lib/app/core/sync/sync_scheduler.dart`), neue Auslöser von Runden kommen dorthin ([docs/sync.md](docs/sync.md#steuerung-der-runden)). Einzige Zeitgrenze der App: 60 s je Anfrage an `/v1/sync` per `CancelToken` im Kern, sonst keine Timeouts ([docs/app.md](docs/app.md#entscheidungen)).
- Der Tab „Liste“ (`ShoppingListScreen`, `src/app/lib/app/features/shopping_list/widgets/screen/`) und sein Kopf `ShoppingListHeader` binden die reinen Views unter `views/` an die Logikschicht an. Das Optionsmenü öffnet nur `openShoppingListMenu`, die Listenauswahl nur `openShoppingListSwitcher` (beide unter `widgets/sheets/`), die Sortierseite ist die Wurzel-Route `ShoppingCategoryOrderRoute`. Ohne geöffnete Liste öffnet der Optionsknopf das Rumpfmenü (`ShoppingListStubMenuView`), damit die Einstellungen im Tab immer erreichbar sind. Erscheint der Hinweis auf eine von außen verschwundene Liste, öffnet sich die Listenauswahl nur, solange der Tab sichtbar ist (`useVanishedListSwitcher`); bis dahin schließen die Sheets und Dialoge der Liste und die Sortierseite still ([docs/app.md](docs/app.md#einkaufsliste)).
- Beispiel- und Füllartikel entstehen nur über `ShoppingSampleItems` (`src/app/lib/app/features/shopping_list/providers/items/shopping_sample_items_provider.dart`) und sind nur sichtbar und erreichbar, wenn `shoppingDebugToolsProvider` (`src/app/lib/app/features/shopping_list/providers/screen/shopping_debug_tools_provider.dart`: Debug-Build oder Flavor `local` bzw. `development`) wahr ist: `shoppingSampleItemsProvider` wirft bei geschlossenem Tor, `openShoppingListMenu` liest ihn nur im offenen Zweig und reicht `ShoppingDebugMenuSection` an beide Menüs, Views prüfen das Tor nie ([docs/app.md](docs/app.md#einkaufsliste)).
- Marktkategorien erscheinen nur über `CategoryTile`; Icon-Asset und Farbfamilie je Kategorie stehen nur in `MarketCategoryAppearance` (`src/app/lib/app/features/shopping_list/views/categories/market_category_appearance.dart`), die Icons nur als SVG unter `src/app/assets/icons/categories/`. Mengen formatieren nur `formatQuantity` (`src/app/lib/app/features/shopping_list/models/items/quantity_format.dart`) und `quantityLabel` (`src/app/lib/app/features/shopping_list/views/items/quantity_label.dart`), die Views nutzen kein Paket zur Zahlenformatierung ([docs/app.md](docs/app.md#entscheidungen)).
- IDs der App nur aus `newUuid()` (`src/app/lib/app/core/identifiers/new_uuid.dart`).
- Modelle (Klassen und Enums), Ergebnisse und Zustände nur mit dart_mappable, nie freezed und nie als handgeschriebene Klassen mit eigenem `==`: Der Generator erzeugt `==` und `hashCode`, ungenutztes `toJson` und `copyWith` entfernt Tree Shaking. Enums unter `src/app/lib/app/features/shopping_list/models/` tragen `@MappableEnum()` (etwa `MarketCategory`). Einziger handgeschriebener Altbestand ist `SyncRoundOutcome` (`src/app/lib/app/core/sync/sync_round_outcome.dart`), keine Vorlage.
- Den Kopf eines Tabs zeigt die `HomePage` für jeden Tab per `HomeHeader`, kein Tab baut einen eigenen Kopf und keiner scrollt ihn weg. Einzige Ausnahme ist der Tab „Liste“ (Entscheidung des Nutzers vom 2026-12-09): Die `HomePage` lässt den Kopf für ihn weg, `ShoppingListScreen` zeigt `ShoppingListHeader` selbst, mit geöffneter Liste als `ScrollAwayHeader` des Baukastens über dem haftenden Eingabefeld, sonst fest über dem Inhalt; `useVanishedListSwitcher` läuft deshalb in `ShoppingListScreen`, nie im Kopf, der beim Wechsel der Zustände neu entsteht. `HomeHeader` hat die Plätze Titel, Untertitel, Titel-Tipp (`onTitleTap` nur mit `titleTapHint`), langer Druck auf den Titel (`onTitleLongPress` nur mit `titleLongPressLabel` und nur mit Titel-Tipp) und `trailing` (Standard ist der Einstellungen-Knopf, im Tab „Liste“ füllt `ShoppingListHeader` Titel, Titel-Tipp, langen Druck (Umbenennen) und den Optionsknopf) und reicht sie an `ScreenHeader` des Baukastens weiter, Unterseiten (Einstellungen, Konto, Sortierung) und der Schritt „Anmelden“ des Onboardings zeigen `SubpageHeader` des Baukastens, keine `AppBar` ([docs/app.md](docs/app.md#einkaufsliste)).
- Tokens (Farben, Typografie, Abstände, Radien, Bewegung) und Theme nur unter `src/app/lib/app/ui_kit/foundations`. `app_theme.dart` setzt `ColorScheme`, `TextTheme` und die Component-Themes zusammen, jedes Component-Theme liegt in einer eigenen Datei unter `themes/` (`build<Komponente>Theme`). Werte kommen aus dem Board „Design-Basis“, fehlende nach [#212](https://github.com/Murmli/MurmliV2/issues/212). Abstände in Views und Komponenten nur aus `AppSpacing`, keine freien Zahlen ([docs/app.md](docs/app.md#ui-baukasten)).
- Der Baukasten (`src/app/lib/app/ui_kit/**`) importiert nur eigene Dateien sowie die Pakete und Dart-Bibliotheken der Allowlist in `src/app/test/app/architecture/import_boundary_test.dart`, nie `core/`, `features/` oder `lib/i18n/`; ein weiteres Paket nur über einen bewussten Eintrag in dieser Allowlist. `foundations` importiert nie `components`. Komponenten liegen unter `src/app/lib/app/ui_kit/components` (ein öffentliches Widget je Datei) und bekommen Texte, Icons und Callbacks als Parameter, nie `context.t`, Riverpod, Router oder Plugins. Varianten einer Komponente nur als benannte Enums, deren Werte Maße und Farben festlegen (etwa `IconTileSize`, `IconTileTone`, `ListEntryVariant`, `CategoryTileSize`, `CardSliverVariant`, `BottomSheetHeight`, `InlineNoticeTone`), nie als freie `double`-, `Color`-, `EdgeInsets`- oder `TextStyle`-Parameter; ein neuer Wert nur als neuer Enum-Wert. `CategoryTile` kennt keine Marktkategorie, Familie und Icon-Asset bzw. Symbol kommen als Parameter ([docs/app.md](docs/app.md#ui-baukasten)).
- Die App öffnet Dialoge nur über die `show…`-Funktionen des Baukastens (`showConfirmationDialog`, `showSlideToConfirmDialog`, `showMessageDialog`, `showTextInputDialog`) und Sheets nur über `showAppBottomSheet`, nie über `AlertDialog`; `showDialog` und `showModalBottomSheet` stehen nur in diesen Funktionen. Dialog- und Sheet-Widgets des Baukastens bekommen Callbacks und rufen nie selbst `Navigator.pop` auf, Views und Sheet-Inhalte der Features rufen nie `Navigator`, nur die `show…`-Funktionen schließen (ein Sheet liefert sein Ergebnis über das `close`, das die Funktion dem Builder gibt) und von außen die Funktion `closeNamedOverlays` des Baukastens (`src/app/lib/app/ui_kit/components/sheets/overlay_route_settings.dart`); Feature-Code entfernt die Route eines Sheets oder Dialogs nie selbst (kein `pop`, `maybePop`, `popUntil` oder `removeRoute` über Router oder Navigator). Die `show…`-Funktionen und `showAppBottomSheet` nehmen optional `routeSettings` an, das die Route benennt, und geben den Namen eines benannten Sheets oder Dialogs an alles weiter, was aus ihm heraus öffnet (`overlayRouteSettings`); Overlays der Liste tragen `shoppingListOverlaySettings` und schließen von außen nur über `closeShoppingListOverlays(ref)` (`src/app/lib/app/features/shopping_list/widgets/sheets/shopping_list_overlays.dart`), das `closeNamedOverlays` mit dem Root-Navigator ruft. Das `popUntilRouteWithName(HomeRoute.name)` der Sortierseite ist Seitennavigation, die eine Nachfrage zum Zurücksetzen obenauf mitnimmt, kein Weg, Overlays der Liste zu schließen ([docs/app.md](docs/app.md#ui-baukasten), [docs/app.md](docs/app.md#einkaufsliste)).
- Nur Aktionen, die Daten ohne „Rückgängig“ entfernen, sind rot (`isDestructive` bzw. `categoryRed`); Entfernen mit „Rückgängig“ bleibt neutral.
- Haptisches Feedback nur über `AppHaptics` (`src/app/lib/app/ui_kit/foundations/app_haptics.dart`), nie `HapticFeedback` direkt; `AppHaptics.enabled` (Schalter „Vibration“) setzt nur `HapticsEnabled` (`src/app/lib/app/core/haptics/haptics_enabled_provider.dart`); ein neuer Moment bekommt eine der fünf Stufen und kommt in die Entscheidung „Haptik als Schema“ ([docs/app.md](docs/app.md#entscheidungen)).
- `ListEntry` zeichnet genau eine `ListTile` (vorn entweder `icon` oder ein `leading`-Widget), `SwitchEntry` genau eine `SwitchListTile`, und `TabPlaceholder`, `SlideToConfirm`, `FloatingNavigationBar` (die Tests suchen sie nach Typ und lesen `selectedIndex`) und `HomeHeader` bleiben eigene Klassen, weil bestehende Tests sie so finden ([docs/app.md](docs/app.md#ui-baukasten)).
- In `src/app/lib/app/features/**` stehen `ref`, `WidgetRef`, `Ref` und Riverpod-Importe nur unter `<feature>/widgets/` und `<feature>/providers/`; Seiten setzen nur Widgets zusammen. `<feature>/views/` (reine Views) importiert nur die erlaubten `dart:`-Bibliotheken, `flutter`, `material_ui`, `flutter_hooks`, `flutter_svg`, `ui_kit/`, `lib/i18n/` sowie `models/` und `views/` des eigenen Features, nie `models/` oder `views/` eines anderen Features. Kein `Timer(`, `Timer.new(`, `Timer.periodic(` oder `Future.delayed(` in Features, auch mit Typargument, höchstens 250 Zeilen (wie `wc -l`) je nicht generierter Datei in Features, Baukasten und `src/widgetbook/lib`. Höchstens 10 Dart-Dateien direkt in jedem Ordner von `src/app/lib`, `src/app/test` und `src/widgetbook/lib`, ohne `*.g.dart`, `*.gr.dart`, `*.mapper.dart` und die von drift erzeugten Schemas unter `src/app/test/drift/app_database/generated/`; darüber kommen die Dateien in Unterordner je Teilbereich mit englischem Namen (etwa `models/lists/`, `components/dialogs/`), Dateien ohne klaren Teilbereich bleiben im Elternordner. Die Schichtordner (`models/`, `providers/`, `views/`, `widgets/`, `data/`, `sync/`) bleiben bestehen, die Unterordner liegen in ihnen, und Testordner mit Tests je Datei spiegeln die Unterordner von `lib/`. Die Tests unter `src/app/test/app/architecture/` prüfen das in `flutter test`, Ausnahmen nur mit Grund in der Ausnahmeliste des jeweiligen Tests ([docs/app.md](docs/app.md#ui-baukasten)); die einzige Zeitgeber-Ausnahme ist `timerExceptions` in `feature_timer_test.dart` für den Mock des Parsers (`src/app/lib/app/features/shopping_list/data/parser/mock_shopping_item_parser.dart`), sie fällt mit dem echten Parser ([#83](https://github.com/Murmli/MurmliV2/issues/83)) weg.
- Widgetbook: eigenes Flutter-Projekt `src/widgetbook` (Paket `murmli_widgetbook`, Path-Dependency auf `app`), nie `web/` oder Widgetbook-Pakete in der App. Einfaches `Widgetbook(...)` mit einer `MaterialApp` aus `material_ui`, nie `package:flutter/material.dart`, `Widgetbook.material` oder `MaterialThemeAddon`. Addons nur, in dieser Reihenfolge, Gerät (`ViewportAddon`, Standard ist der erste Eintrag iPhone 13, nie das veraltete `DeviceFrameAddon`), Theme (Hell und Dunkel aus `AppTheme`) und Sprache (`AppLocaleAddon`). Jede öffentliche Widget-Klasse unter `ui_kit/components` und unter `features/*/views` braucht einen `@UseCase(type: …)`. Sein `path:` spiegelt den Ordner der Datei, die den Typ deklariert: `[Components]` bzw. `[Features]/<Feature>`, dahinter je Unterordner unter `components/` bzw. `views/` ein Segment (`_` als Leerzeichen, erster Buchstabe groß, etwa `[Components]/Dialogs`, `[Features]/Shopping list/Menus`), auch wenn der Use Case Texte eines Features zeigt; Use Cases anderer Typen (Tokens, Theme) stehen nur unter `[Foundations]/Tokens` oder `[Foundations]/Material`. Die Datei eines Use Case liegt unter `src/widgetbook/lib/use_cases/` im Ordner seines Pfads (klein, `_` statt Leerzeichen, etwa `components/dialogs/`), weitere Unterordner nur unter `foundations/tokens/` und `foundations/material/`. Inhaltstexte in Use Cases nur aus slang, keine Schlüssel nur für das Widgetbook; feste englische Katalogtexte (Seiten- und Gruppentitel, Zustandsbeschriftungen) und der Beispielsatz der Typografie-Seite sind erlaubt; erfundene Beispieldaten (Artikel- und Rezeptnamen) liegen unter `src/widgetbook/lib/support/`. Seine Importe und seine ganze Abhängigkeitskette prüfen die Tests unter `src/app/test/app/architecture/` (`import_boundary_test.dart` direkt, `widgetbook_dependency_chain_test.dart` die Kette ohne `core/`, verbundene Feature-Ordner, Riverpod, Speicher, Netzwerk, Sentry, Anmeldung und `dart:io`, `use_case_completeness_test.dart` die Use Cases) ([docs/app.md](docs/app.md#widgetbook)).
- Stolperfallen des Widgetbooks: `widgetbook_generator:telemetry` bleibt in `src/widgetbook/build.yaml` aus. Die Lockfile des Widgetbooks entsteht nur aus der der App (`cp ../app/pubspec.lock pubspec.lock`, dann `fvm flutter pub get`) und ändert sich im selben Commit wie jede Paketänderung oder Änderung von `version:` der App. `build_runner` und `auto_route_generator` der App steigen nur zusammen mit `widgetbook_generator`. Schriften erreichen das Widgetbook nur über `loadAppFonts()`.
- Anmeldung nur über `signedInAccountProvider`. Session-Token und JWT liegen nur dort, den sicheren Speicher (`flutter_secure_storage`) nutzt nur er, das JWT wird nie gespeichert. Im Flavor `local` nur E-Mail und Passwort, weder Apple noch Google, E-Mail und Passwort nie außerhalb von `local`. Sonst Apple nur auf iOS und Google nur auf Android. Anmeldedaten von Apple und Google, Nonces, Tokens, E-Mail und Passwort nie loggen oder an Sentry melden.
- Google nur über `google_sign_in_android` und `google_sign_in_platform_interface` (`GoogleSignInPlatform.instance`), nie `google_sign_in` (es linkt das GoogleSignIn-SDK in die iOS-App).
- Sentry nur über `CrashReporting` starten und stoppen, `SentryFlutter.init` und `Sentry.close` nur in `CrashReporter` (`src/app/lib/app/core/crash_reporting/crash_reporter.dart`), Sentry-Optionen nur in `configureCrashReporting` (`src/app/lib/app/core/crash_reporting/crash_reporting_options.dart`). Den Nutzer kennzeichnet in Sentry nur die eigene Konto-Id, gesetzt von `CrashReporting` per `CrashReporter.setUserId`. Kein Test startet die nativen SDKs (`createContainer` ersetzt `crashReporterProvider`). Probleme, die die App selbst behandelt (etwa ein aussortiertes Kommando), meldet nur `CrashReporter.reportProblem`, als Fehler und mit einem Text ohne Nutzereingaben, IDs oder Werte.
- An Sentry gehen nur Fehler, Abstürze, ANRs und Sitzungen (Release Health): kein `sentry_dio`, kein `SentryHttpClient`, kein `sentry_logging`, kein `Sentry.logger`, kein Talker-Observer, der an Sentry meldet. `enablePrintBreadcrumbs`, `recordHttpBreadcrumbs`, `captureFailedRequests` und `sendClientReports` bleiben aus, `tracePropagationTargets` leer, Replay, Tracing und `sendDefaultPii` ungesetzt, `enableAutoSessionTracking` beim Standard (an).
- Sentry meldet Fehler mit ihrem Text (`toString()`), Fehler aus `FlutterError.onError` zusätzlich mit Kontext und Diagnose ihrer `FlutterErrorDetails` (`context`, `informationCollector`). Fehler, deren Text oder Diagnose Nutzereingaben, URLs mit Query oder Bodies enthalten kann, ersetzen den Text wie `ApiTraceInterceptor` bei `DioException` bzw. lassen solche Angaben aus der Diagnose weg.
- Der Abgleich meldet an Sentry nur die Fälle aus [docs/sync.md](docs/sync.md#telemetrie-der-app) (unlesbare Antwort mit 200, übersprungener Datensatz, aussortiertes Kommando, Fehler im Kern), nie Fehlschläge durch fehlendes Netz, die Zeitgrenze oder einen Status außer 200. Sein Logeintrag je Runde nennt nur Ergebnis, Dauer, Zahl der Kommandos, Status-Zahlen und Trace-ID.
- Nach Updates von `sentry_flutter` prüfen, ob die nativen SDKs ungesendete Berichte noch in den Cache-Verzeichnissen aus `CrashReporter` ablegen ([docs/app.md](docs/app.md#entscheidungen)).
- `default-flavor` in `pubspec.yaml` bleibt `development`. Die CI baut nur `development`, übergeben per Input `flavor` von `build-app.yml` in `ci.yml`, `flutter test` läuft ohne `--flavor`.

## Apple

Hintergrund und Entscheidungen: [docs/apple.md](docs/apple.md)

- `build-app.yml` baut iOS immer signiert: `bundle exec fastlane ios prepare_signing flavor:<flavor>`, dann `flutter build ipa`, mit `deliver` legt es die IPA als Artifact ab. Hochladen per `bundle exec fastlane ios upload` nur in `deliver-app.yml` (aus `ci.yml` nur bei Push auf `main`, nach allen Checks, parallel zu `deploy-backend`). Kein `build_app`/gym und kein `flutter build ios --config-only`.
- `bundle exec fastlane` nie lokal oder als Agent ausführen, nur die CI ruft es auf.
- Zertifikate, API-Schlüssel, App IDs, Provisioning-Profile, App-Einträge und Tester legt nur ein Mensch an oder löscht sie. Einzige Ausnahme: das Profil des Flavors, das `sigh` in `prepare_signing` anlegt, wenn es fehlt.
- `APPLE_*` nur als Repository-Secrets, `ci.yml` reicht sie namentlich an `build-app.yml`, an `deliver-app.yml` nur die drei `APPLE_APP_STORE_CONNECT_*`.
- Kein `DEVELOPMENT_TEAM` im Xcode-Projekt committen, auch nicht nach dem Signieren für ein Gerät.
- Entitlements nur in `src/app/ios/Runner/Runner.entitlements` (gilt für alle Configurations). Ein neues Entitlement erst, wenn die Capability an der App ID aktiv und das Profil neu erzeugt ist ([docs/apple.md](docs/apple.md#neue-capability)).
- `src/app/Gemfile.lock` nie von Hand ändern, nur mit dem Docker-Befehl aus [docs/apple.md](docs/apple.md#fastlane-aktualisieren) neu erzeugen (Ruby-Version aus `src/app/.ruby-version`).

## Google Play

Hintergrund und Entscheidungen: [docs/google-play.md](docs/google-play.md)

- `build-app.yml` signiert Android immer mit dem Upload-Schlüssel: den Keystore nur aus `ANDROID_UPLOAD_KEYSTORE` nach `$RUNNER_TEMP` schreiben, Pfad und Passwort nur als Gradle-Properties `murmliUploadKeystoreFile` und `murmliUploadKeystorePassword` per `ORG_GRADLE_PROJECT_*` am Build-Step übergeben. Kein `key.properties`, Keystore und Passwörter nie ins Repo, auch nicht in `src/app/android/gradle.properties`.
- In `src/app/android/app/build.gradle.kts` den Rückfall auf den Debug-Schlüssel ohne beide Properties und den Abbruch bei nur einer behalten. Den Step „Check app bundle“ in `build-app.yml` behalten: Er lässt den Job bei App-Bundles scheitern, die nicht mit dem Upload-Schlüssel signiert sind, und liefert Release und Dist für Sentry sowie den Paketnamen für den Upload.
- bundletool nur mit fester Version und SHA-256 laden.
- Hochladen nach Google Play per `bundle exec fastlane android upload` nur in `deliver-app.yml` (aus `ci.yml` nur bei Push auf `main`, nach allen Checks, parallel zu `deploy-backend`). Den Paketnamen bekommt die Lane nur aus dem Output `android-application-id` von `build-app.yml`, nie fest im Fastfile oder über eine Zuordnung von Flavor zu Paketname.
- `ANDROID_*` nur als Repository-Secrets, `ci.yml` reicht sie namentlich an `build-app.yml`. `GOOGLE_PLAY_SERVICE_ACCOUNT_KEY` (Base64) nur im Environment `development`, `ci.yml` reicht ihn namentlich nur an `deliver-app.yml`, dessen Job Android das Environment mit `deployment: false` nennt.
- Den Schlüssel des Service-Accounts nie in eine Datei schreiben, fastlane bekommt ihn per `json_key_data`, im Speicher aus der Umgebungsvariable dekodiert. Sonst gilt die Regel zu „Remove signing secrets“ unter [CI](#ci).
- Apps, Tester, den Upload-Schlüssel, den Service-Account samt Schlüssel und Berechtigungen sowie Releases in der Play Console legt nur ein Mensch an oder ändert sie, ausgenommen die Releases im internen Test aus `deliver-app.yml`. Der Service-Account behält nur die App-Berechtigung „Release apps to testing tracks“ für die Apps der Flavors, die die CI baut (derzeit „Murmli Dev“). Der erste Upload jeder App läuft von Hand.

## Website

Hintergrund und Entscheidungen: [docs/website.md](docs/website.md)

- Die Website (`src/website`) ist rein statisch (Astro, `output: "static"`) und läuft nur über nginx aus `src/website/Dockerfile` (`nginx.conf` als `conf.d/default.conf`), nie über YARP oder `PublishAsStaticWebsite`.
- Kein JavaScript (kein `<script>`, keine Client-Direktiven, keine Event-Handler-Attribute), nichts von fremden Servern (Schriften, Bilder, Skripte, Analytics), kein Tracking, keine Inline-Styles. Die CSP in `nginx.conf` nie lockern: Das Geheimnis einer Einladung steht im Fragment von `/invite`.
- Seiten nur unter `src/website/src/pages/[locale]/` (außer `404.astro` und den Endpunkten unter `.well-known/`), Texte immer in `de` und `en` in `src/website/src/translations.ts`. Die Sprache von `/` und `/invite` wählt `nginx.conf` per `Accept-Language`, nie per Weiterleitung. `/invite` und die Dateien unter `/.well-known/` antworten nie mit einer Weiterleitung, die AASA-Datei immer als `application/json`. Die Seite `/invite` verlinkt keine eigenen Seiten (das Fragment ginge verloren).
- Die Werte der Dateien unter `/.well-known/` nur aus den Build-Variablen `APPLE_APP_ID`, `ANDROID_APPLICATION_ID` und `ANDROID_CERTIFICATE_FINGERPRINTS` (`astro:env`), nie fest in `src/website`. Sie setzt nur `AddWebsite` (`src/backend/Murmli.Backend.Aspire/Website/Extensions.cs`) als Build-Argumente aus `Apple:TeamId` und `Apple:BundleIdentifier`, `Android:ApplicationId` und `Android:CertificateFingerprints`.
- Kommt für eine Android-App ein Signaturschlüssel hinzu oder ändert er sich, seinen SHA-256 in derselben Änderung in `Android:CertificateFingerprints` ihrer Umgebung eintragen ([docs/website.md](docs/website.md#wenn-sich-ein-wert-ändert)).
- Die Node-Version in `src/website/.nvmrc` und im Basis-Image des `Dockerfile` gleich halten, beide nur als Major.
