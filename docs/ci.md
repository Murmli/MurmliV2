# CI

Auslieferung von `main`: `deploy-backend.yml` ([azure.md](azure.md)) wartet nur auf `lint`, `test` und `vulnerability-scan`. `deliver-app.yml` nach TestFlight ([apple.md](apple.md#upload-nach-testflight)) und Google Play ([google-play.md](google-play.md#upload-nach-google-play)) sowie parallel `deploy-widgetbook.yml` auf GitHub Pages ([Widgetbook](#widgetbook)) warten zusätzlich auf `build-app` und `build-widgetbook`.

Lokale Checks (Befehle unter „Lokale Checks“ der [Bereichsregeln](../AGENTS.md#bereichsregeln)):

- `dotnet test` braucht Docker, Node aus `src/auth/.nvmrc` (die AppHost-Tests starten `auth`, Aspire führt davor `npm install` in `src/auth` aus) und beim ersten Build Netzwerk für `dnx aspire.cli` (sonst ASPIRE009). Die AppHost-Tests bauen außerdem die Images der Website aus `src/website/Dockerfile` und des Admin-Bereichs aus `src/admin/Dockerfile` (Docker-Builds mit `npm ci`, brauchen beim ersten Lauf Netzwerk).
- `dotnet restore` meldet neue Advisories nur mit `--force`.
- Das Widgetbook braucht zuerst die generierten Dateien der App (`build_runner` in `src/app`), seine eigenen kommen danach. In Git Bash wandelt MSYS `--base-href /MurmliV2/` in einen Windows-Pfad um, solange nicht `MSYS_NO_PATHCONV=1` davorsteht (PowerShell und die Linux-CI sind nicht betroffen).

Lasttests laufen nie in der CI ([#137](https://github.com/Murmli/MurmliV2/issues/137), [sync.md](sync.md#lasttests)). Die Simulation läuft in der CI in zwei Umfängen ([Simulation des Abgleichs](#simulation-des-abgleichs)).

## Übersprungene Jobs

In Pull Requests laufen Lint, Tests und Builds nur für die betroffenen Bereiche. Die Action `.github/actions/detect-changes` leitet sie im Job `changes` von `ci.yml` aus den geänderten Dateien ab:

| Geänderter Pfad | Betroffene Bereiche |
| --- | --- |
| `src/app`, `src/widgetbook` | `app` (App und Widgetbook) |
| `src/backend` | `backend` |
| `src/auth` | `auth`, `backend` |
| `src/website` | `website`, `backend` |
| `src/admin` | `admin`, `backend` |
| `src/sync-cases` | `app`, `backend` |
| `docs`, `.agents`, `.claude`, `.vscode` sowie `AGENTS.md`, `CLAUDE.md` und `README.md` im Wurzelverzeichnis | keiner |
| alles andere, etwa `.github`, `.gitignore` oder ein unbekannter Bereich | alle |

- Der Diff vergleicht den Merge-Commit des Pull Requests mit seinem ersten Elternteil. In einem Stack enthält dieser schon die Ebenen darunter, es zählt also nur die eigene Ebene.
- Auf `main` und bei leerem Diff gelten alle Bereiche als betroffen. `vulnerability-scan` läuft immer.
- Überspringen ist sicher, weil ein Pull Request vor dem Merge auf dem Stand von `main` sein muss: Den übersprungenen Bereich hat `main` in diesem Stand schon geprüft. Was in einem Stack die Ebenen darunter ändern, prüfen deren eigene Pull Requests.
- Ein von Hand geänderter Basis-Branch startet keinen Lauf: Die für die alte Basis übersprungenen Jobs gelten weiter als bestanden, auch wenn der Pull Request gegen die neue Basis mehr Bereiche ändert. Erst ein neuer Head prüft sie, ein „Re-run all jobs“ nimmt wieder den alten Merge-Commit.

### Schon geprüfte Bereiche

Hat ein Pull Request einen betroffenen Bereich mit genau demselben Inhalt schon einmal vollständig grün geprüft, etwa vor einem Rebase, überspringt der nächste Lauf auch dessen Jobs:

- `detect-changes` bildet je Bereich einen Fingerabdruck über Modus, Blob und Pfad aller Dateien des Merge-Commits, die nach der Tabelle oben auf ihn wirken. Diff und Fingerabdruck nutzen dieselbe Zuordnung (`detect-changes.sh`), jede Änderung an `.github` oder einem unbekannten Pfad ändert also jeden Fingerabdruck. Das Überspringen ist sicher, weil derselbe Fingerabdruck dieselben Dateien bedeutet, die derselbe Pull Request schon mit denselben Workflows grün geprüft hat.
- Der Job `remember-checked-areas` legt je geprüftem Bereich einen Merker im Cache von GitHub Actions ab, aber nur, wenn jeder Workflow mit einem Job für den Bereich `success` meldet. Ein roter Job in Lint, Tests oder Builds verhindert alle Merker, ein durch sein Zeitlimit abgebrochener nur die der Bereiche, die sein Workflow prüft. Die Bedingungen verlangen `success` statt nur „kein Fehler“, weil ein Workflow mit einem so abgebrochenen Job dem Aufrufer weder `failure` noch `cancelled` meldet (beobachtet 2026-12-27). Der Job ist kein Pflicht-Check. Der Schlüssel enthält Bereich, ISO-Kalenderwoche (UTC) und Fingerabdruck.
- `changes` sucht nur in Pull Requests nach dem genauen Schlüssel und listet die deshalb übersprungenen Bereiche in der Zusammenfassung des Laufs auf. Ohne Merker oder ohne Antwort des Caches läuft alles. `main` schreibt und liest keine Merker, `vulnerability-scan` und die Simulation laufen immer wie bisher.
- GitHub legt Caches eines Pull Requests unter dessen Merge-Ref ab (`refs/pull/<Nummer>/merge`), kein anderer Pull Request und kein Branch kann sie lesen. Dieselbe Änderung in einem zweiten Pull Request wird also neu geprüft.
- Grenzen: Was nicht im Repo steht, sieht der Fingerabdruck nicht, etwa neue Werkzeuge auf den Runnern, geänderte Secrets oder neue Versionen der Actions hinter einem Major-Tag. Das fällt spätestens in der nächsten Kalenderwoche oder im Lauf auf `main` auf. Wer die Workflows in seinem Pull Request ändern kann, könnte einen Merker auch fälschen; er könnte die Checks dort aber ebenso direkt entfernen.
- „Re-run failed jobs“ behält das Ergebnis von `changes`, wiederholt nur die roten Jobs und legt danach die Merker an. „Re-run all jobs“ sucht neu und überspringt nach einem grünen Lauf dessen Bereiche. Einen vollen Lauf erzwingt, wer vorher die Caches des Pull Requests löscht: `gh cache delete --all --ref refs/pull/<Nummer>/merge`, danach „Re-run all jobs“.

## App

- Das R8-Mapping lädt das Sentry Android Gradle Plugin schon im Build, nur mit der Gradle-Property `sentryUploadProguardMapping` (gesetzt per `ORG_GRADLE_PROJECT_sentryUploadProguardMapping`). Ohne sie bleibt es im Dry-Run und bettet nur die UUID des Mappings in die App ein. Dart-Symbole und native Debug-Dateien lädt danach `dart run sentry_dart_plugin`, das Mapping nicht (`upload_proguard: false` im Abschnitt `sentry:` der `pubspec.yaml`).
- Bytecode ändert das Gradle-Plugin nur über die standardmäßig aktive `runtimeOptimizations`: Sie ersetzt in zwei Klassen des Sentry-SDK Prüfungen zur Laufzeit (verfügbare Klassen, Manifest-Metadaten) durch Werte aus dem Build.
- Release und Dist: Die Apps melden den Release `<ID>@<Version>+<Build>` ihres Builds (`development` mit `de.murmli.app.dev`). Der Abschnitt `sentry:` der `pubspec.yaml` nennt nur `de.murmli.app` mit Version und Build-Nummer der `pubspec.yaml` und gilt nur ohne `SENTRY_RELEASE`. Die CI übergibt deshalb `SENTRY_RELEASE` und `SENTRY_DIST` (`<Build>`) der gebauten App: iOS aus der `Info.plist` des Archivs, Android per bundletool aus dem Manifest des App-Bundles ([google-play.md](google-play.md#build-in-der-ci)). Ohne Commit-Zuordnung (`commits: false`), sie bräuchte eine Repository-Integration in Sentry.
- `SENTRY_AUTH_TOKEN` ist ein Organisations-Token (enthält Organisation und Region) und liegt nur im Environment `development`. Environment-Secrets erreichen nur Jobs, die das Environment nennen, `ci.yml` muss das Secret trotzdem namentlich an `build-app.yml` durchreichen. Ein fehlendes Secret käme als leerer String an, den `sentry_dart_plugin` erst beim Upload ablehnt, deshalb prüft der Job es vor dem Build.
- `vulnerability-scan.yml` scannt `src/app` rekursiv und damit auch `Gemfile.lock`: fastlane läuft in der CI mit den Apple-Secrets und dem Schlüssel für Google Play ([google-play.md](google-play.md#secrets)).

## Widgetbook

- `.github/actions/setup-widgetbook` ruft `setup-app` auf (Flutter aus `src/app/.fvmrc`, `pub get --enforce-lockfile` und build_runner der App), danach `pub get --enforce-lockfile` und build_runner in `src/widgetbook` ([app.md](app.md#widgetbook)).
- Jobs `Widgetbook` in `lint.yml` (Lockfile-Prüfung `tool/check_lockfiles.dart`, Format, Analyze), `test.yml` (`flutter test`) und `vulnerability-scan.yml` (OSV-Scanner über `src/widgetbook`).
- `build-widgetbook.yml` baut das Widgetbook als Release-Web-App mit dem Base-Href der Pages-Adresse (aus dem Repository-Namen), ohne Flavor. Nur mit dem Input `publish`, den `ci.yml` nur bei Push auf `main` setzt, lädt der Job `Web` danach `src/widgetbook/build/web` per `actions/upload-pages-artifact` als Artifact `github-pages` hoch; Pull Requests veröffentlichen nichts. Das Artifact bleibt nach dem Standard der Action einen Tag erhalten: Ein späteres „Re-run failed jobs“ des Deploys scheitert dann, und erst der nächste Push auf `main` veröffentlicht wieder. `deliver-app` und `deploy-widgetbook` warten in `ci.yml` auf den Job, `deploy-backend` nicht.
- `deploy-widgetbook.yml` veröffentlicht dieses Artifact im Job `Pages` per `actions/deploy-pages` in die Umgebung `github-pages`, deren `url` die `page_url` des Deploys ist (https://murmli.github.io/MurmliV2/); der Job hat keinen Checkout und der Workflow keinen eigenen Auslöser. Die feste Gruppe `pages` des Jobs mit `cancel-in-progress: false` lässt einen laufenden Deploy zu Ende laufen, ein wartender wird vom nächsten wartenden ersetzt: Bei drei oder mehr schnellen Pushes fällt ein mittlerer Deploy als abgebrochen aus, online kommt der neueste. Sonst serialisiert nichts die Läufe auf `main`, denn die Gruppe von `ci.yml` enthält bei Push die `run_id` und ist je Lauf eigen. Ein älterer Lauf, der seinen Deploy erst nach einem neueren erreicht, oder ein von Hand wiederholter älterer Lauf veröffentlicht deshalb seinen älteren Stand, bis der nächste Push auf `main` ihn ersetzt. Pages mit der Quelle „GitHub Actions“ und die Beschränkung der Umgebung `github-pages` auf `main` richtet nur ein Mensch ein; fehlen sie, scheitert der Deploy.
- Die Seite trägt `<meta name="robots" content="noindex">` in `src/widgetbook/web/index.html` ([Entscheidungen](#entscheidungen)).

## Simulation des Abgleichs

Die [Simulation der App](sync.md#simulation-der-app) läuft in zwei Umfängen, beide über die Action `.github/actions/run-sync-simulation`:

| | Kleiner Lauf | Großer Lauf |
| --- | --- | --- |
| Workflow | `sync-simulation-pull-request.yml` | `sync-simulation-main.yml` |
| Auslöser | Pull Requests, die `src/app`, `src/backend`, `src/sync-cases`, die Workflows der Simulation oder die Actions `run-sync-simulation` und `setup-app` ändern | jeder Lauf von `ci.yml` auf `main`, den ein Push gestartet hat und der nicht abgebrochen wurde, auch ein roter |
| Umfang | fester Ablauf und Startwerte 1 bis 5 mit je 100 Schritten, in allen drei Modi | 500 Startwerte mit je 400 Schritten in allen drei Modi, verteilt auf zehn Jobs mit je 50 |
| Startwerte | nur feste, damit ein Pull Request nicht wegen eines Fehlers rot wird, den er nicht verursacht hat | 1 bis 250 immer, dazu je Lauf 250 neue aus der Laufnummer, die ein Re-run behält |
| Dauer (gemessen 2026-12-26, mit drei Geräten je Lauf statt heute fünf) | knapp 4 Minuten | 11 bis 14 Minuten je Job, die zehn Jobs laufen gleichzeitig |

- Keiner der beiden ist ein Pflicht-Check, und keiner hält Merge, Deploy oder Auslieferung auf.
- Der große Lauf prüft den Commit, den die CI geprüft hat, und nennt ihn im Titel. Der Commit, den GitHub sonst zum Lauf zeigt (Liste, `headSha`), ist der beim Start neueste auf `main` und kann abweichen. Es läuft höchstens einer gleichzeitig, ein wartender wird vom nächsten ersetzt.
- `workflow_run` wirkt erst, wenn die Datei auf `main` liegt. Änderungen am großen Lauf zeigen sich deshalb nicht im Pull Request.

Schlägt ein Lauf fehl:

- Im großen Lauf nennt der Name des Jobs die Art der Startwerte (`Fixed` oder `New`) und ihren Bereich. Das Protokoll des Jobs nennt den Startwert, die Ursache und den Befehl zum Wiederholen. Die Protokolle von Umgebung und Testlauf liegen als Artifact `sync-simulation-logs…` am Lauf.
- Ein fehlgeschlagener fester Startwert deutet auf die letzten Änderungen, ein neuer kann auch einen älteren Fehler gefunden haben.
- Einen roten Lauf nie wiederholen, nur damit er grün wird: Seltene Fehler blieben sonst verborgen.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| `main` geschützt, Ready for review und Merge nur durch einen Menschen | Jeder Merge auf `main` deployt Dev. |
| Concurrency für aufgerufene Workflows nur in `ci.yml` | In Called Workflows blockiert oder cancelt sie den Caller. Die beiden `sync-simulation-*.yml` haben einen eigenen Auslöser und setzen ihre Gruppe selbst. |
| Gruppe `deploy-dev` am Job, ohne Cancel | Ein Abbruch bräche laufende ARM-Deployments ab. |
| Keine Gruppe am aufrufenden `deploy-backend`-Job | Sonst wartet der Deploy auf eine Sperre, die sein eigener Caller hält. |
| Gruppe `google-play-upload` am Android-Job von `deliver-app.yml`, ohne Cancel | Gleichzeitige Uploads nach Google Play scheitern gegenseitig ([google-play.md](google-play.md#entscheidungen)). |
| Gruppe `pages` am Job `Pages` von `deploy-widgetbook.yml`, ohne Cancel | Ein Abbruch ließe einen halb veröffentlichten Stand stehen. Ein wartender Deploy wird vom nächsten wartenden ersetzt, online kommt so der neueste Stand. |
| Keine Gruppe am aufrufenden `deploy-widgetbook`-Job | Sonst wartet der Deploy auf eine Sperre, die sein eigener Caller hält. |
| Pages-Artifact nur mit dem Input `publish`, kein zweiter Build zum Veröffentlichen | Online steht genau der Build, den der Lauf geprüft hat. Verworfen: ein Deploy-Workflow, der selbst neu baut. |
| Kein `workflow_dispatch` am Deploy-Workflow | Ein zweiter Weg zum Deploy bräuchte einen eigenen Build. Neu veröffentlicht der nächste Push, nach einem gescheiterten Deploy ein „Re-run failed jobs“ durch einen Menschen. |
| Pages-Deploy ohne Schalter und ohne `continue-on-error` | Ein gescheiterter Deploy, etwa ohne aktivierte Pages, soll den Lauf rot machen wie Upload-Fehler. Backend-Deploy und Auslieferung hängen nicht von ihm ab. |
| `deploy-widgetbook` wartet auf alle fünf Checks und läuft bei jedem Push auf `main` | Online steht nur ein Stand, der komplett grün war, wie bei `deliver-app`. Die [Erkennung der Bereiche](#übersprungene-jobs) wirkt nur in Pull Requests, auf `main` läuft alles. Verworfen: nur `build-widgetbook` abwarten (ein roter Stand könnte online gehen). |
| Kein `actions/configure-pages` | Der Base-Href kommt schon aus dem Repository-Namen; Upload und Deploy brauchen die Action nicht. |
| `noindex` als Meta-Tag statt `robots.txt` | Das Widgetbook ist ein Werkzeug fürs Team, kein Produktauftritt. Eine `robots.txt` liest eine Suchmaschine nur an der Wurzel der Domain, bei einer Projektseite also nie. |
| Bedingung `inputs.<Bereich>` an den Jobs der Called Workflows, nicht am aufrufenden Job in `ci.yml` | Ein übersprungener Job meldet seinem Pflicht-Check (etwa `build-app / iOS`) Erfolg. Ein übersprungener Aufruf meldet nur `build-app`, der Pflicht-Check bliebe für immer offen. Genau das ist gewollt, wenn `changes` scheitert: Der Pull Request bleibt blockiert, statt ungeprüft durchzugehen. |
| Merker für [schon geprüfte Bereiche](#schon-geprüfte-bereiche) je Bereich, nur aus Pull Requests und höchstens eine Kalenderwoche gültig | Nach einem Rebase liefen sonst alle Checks erneut, obwohl sich am Bereich nichts geändert hat. Verworfen: ein Merker je Job (jeder Job bräuchte eigene Schritte zum Suchen und Speichern, und ein roter Lauf hinterließe trotzdem Merker), Merker auch von `main` (sie gälten in jedem Pull Request, ein falscher also überall), kein Ablauf (Änderungen an Runnern und Werkzeugen blieben in lange offenen Pull Requests unbemerkt). |
| Kein `paths`-Filter am Auslöser von `ci.yml` | Ohne Lauf melden sich die Pflicht-Checks nie, und der Pull Request wartet für immer. |
| Eigene Action mit `git diff` statt einer fremden | Ein `git diff` gegen den ersten Elternteil reicht, eine weitere Abhängigkeit in der CI entfällt. |
| `deploy-backend` wartet nicht auf `build-app` und `build-widgetbook` | Ein fehlender macOS-Runner blockierte sonst auch Dev. In Kauf genommen: Auf Dev kann ein Backend laufen, dessen App-Build aus demselben Commit rot ist. |
| Build des Admin-Bereichs als Schritt in `test / Admin` | `ng test` prüft Typen und Templates nur in Dateien, die ein Test importiert, das Budget von 0 B für Styles von Komponenten prüft nur `ng build`, und Biome prüft keine Typen. Der Build dauert Sekunden, `deploy-backend` wartet ohnehin auf `test`, und das echte Image baut `test / Backend`. Verworfen: ein eigener Workflow `build-admin.yml`, er bräuchte einen weiteren Job in `ci.yml` und in den `needs` jeder Auslieferung. |
| Backend-Formatierung nur mit `dotnet format` (ohne `.editorconfig`) | Verworfen (2026-11-14): CSharpier bricht Argumente nur nach Zeilenbreite um und widerspricht dem vollen `dotnet format`. ReSharper `jb cleanupcode` erzwingt ein Argument pro Zeile, verlängert den Code aber stark, ist 190 MB groß, proprietär und ohne Prüfmodus. `dotnet format` kann Argumentlisten weder umbrechen noch prüfen. |
| `setup-widgetbook` ruft `setup-app` auf, statt es zu erweitern | Jeder App-Job löste sonst ein zweites Paket auf. |
| Der Repository-Name erreicht den Build-Schritt des Widgetbooks nur über `env` | So steht kein Ausdruck im `run`-Text. |
| osv-scanner-action auf exakter Version | Die Action hat keinen gleitenden Major-Tag. |
| `tsc --noEmit` mit dem Stub `src/auth/src/types/bun-sqlite.d.ts` statt `skipLibCheck` | Better Auths Typen importieren `bun:sqlite`, ohne Stub scheitert `tsc`. `skipLibCheck` machte die Option `database` still zu `any`. |
| Symbole nur aus der CI bei Push auf `main` | Symbole passen nur zu dem Build, aus dem sie stammen. Das Token bleibt aus Pull Requests und lokalen Umgebungen heraus. |
| Kein `--obfuscate` | `--split-debug-info` reicht für lesbare Stacktraces. Laut Flutter lieferten mit Obfuscation `runtimeType` und `Enum.toString()` verschleierte Namen, und Issue-Titel bräuchten die Obfuscation-Map. |
| R8-Mapping über das Sentry Android Gradle Plugin | Das Android-SDK ordnet das Mapping über eine UUID in den Assets der App zu, die das Plugin vor R8 erzeugt. `sentry_dart_plugin` lädt das Mapping seit 3.7.0 standardmäßig selbst hoch, unter einer UUID aus der Map-ID von R8, die die App nicht meldet; `upload_proguard: false` verhindert diesen zweiten, nutzlosen Upload. |
| Upload-Fehler lassen den Job scheitern | Fehlende Symbole sollen auffallen, auch um den Preis einer blockierten Auslieferung von App und Widgetbook. Den Backend-Deploy halten sie nicht auf. |
| Environment mit `deployment: false` | Build- und Upload-Jobs deployen nichts, Deployments nach `development` stammen nur aus `deploy-backend.yml`. |
| Backend-Job mit `timeout-minutes: 20` | Die Tests des Abgleichs mit gleichzeitigen Anfragen können bei einem Fehler hängen; ohne Timeout liefe der Job bis zum Standard von 6 Stunden. |
| Route-Handler der API beim Build erzeugt (`EnableRequestDelegateGenerator` in `Murmli.Backend.Api.csproj`) | Sonst übersetzt jeder `ApiHost` der Tests seine Endpunkte zur Laufzeit. `Murmli.Backend.Api.Tests` dauerte ohne 396 und 338 Sekunden, mit 252 und 229 (gemessen 2026-12-27, lokal, 4 Kerne, 4 Threads, Testdatenbank im RAM, Klassen in der Reihenfolge der CI). Verworfen, weil es danach kaum noch etwas brachte (am selben Tag, 2 Kerne): 8 statt 4 Threads (2 % schneller), Konsolen-Log erst ab `Warning` (1 %). |
| `SyncCleanupServiceTests` startet in `Murmli.Backend.Api.Tests` als Erste (`LongestTestClassFirst`) | Ein Test darin wartet eine Minute echte Zeit. xunit ordnet die Klassen nach einem Hash, in den der Pfad der Assembly eingeht; in der CI begann diese spät und lief am Ende allein. Unter denselben Bedingungen wie oben sanken 252 und 229 Sekunden auf 198 und 189. Verworfen: auch `ItemRefinementRunnerTests` vorziehen (kein messbarer Gewinn). |
| Image der Testdatenbank lädt im Backend-Job neben dem Build | Testcontainers lädt es sonst erst nach dem Build und hält die Tests rund 20 Sekunden auf (CI, 2026-12-26). Der Schritt liest den Namen aus `PostgresFixture`, die Version steht so nicht ein zweites Mal im Workflow. Scheitert das Laden, warnt der Lauf nur, und Testcontainers lädt selbst. Verworfen: ein eigener Schritt mit `background: true`, actionlint 1.7.12 lehnt ihn ab ([rhysd/actionlint#693](https://github.com/rhysd/actionlint/issues/693)). |
| Widgetbook-Jobs mit `timeout-minutes` 20 (`Web`) und 10 (`Pages`) | Ein hängender Build oder Deploy liefe sonst bis zum Standard von 6 Stunden und hielte die feste Gruppe `pages` besetzt. |
| Simulation in Pull Requests per `pull_request` statt `workflow_run` | `workflow_run` kann auf Secrets und Schreibrechte zugreifen, und das Repository ist öffentlich. Einen Pflicht-Check gibt es hier nicht, deshalb ist ein `paths`-Filter erlaubt. |
| Große Simulation per `workflow_run`, auch nach roter CI | Von 77 CI-Läufen auf `main` bis 2026-12-26 waren 15 rot, 12 davon nur wegen eines abgebrochenen iOS-Jobs, keiner wegen Tests. Verworfen: nur nach grüner CI. |
| Große Simulation checkt `head_sha` aus | `GITHUB_SHA` ist bei `workflow_run` der neueste Commit auf `main`, nicht der, den die CI geprüft hat. |
| Neue Startwerte aus der Laufnummer statt zufällig | Jeder Lauf bekommt andere, und ein Re-run prüft dieselben noch einmal. |
| Höchstens eine große Simulation gleichzeitig | Drei schnelle Merges belegten sonst 30 Runner. |
| Simulations-Jobs mit `timeout-minutes` 20 (kleiner Lauf) und 60 (großer Lauf) | Ein hängender Lauf liefe sonst bis zur eigenen Grenze des Befehls, beim kleinen rund 40 Minuten, beim großen mehrere Stunden, und der große hielte den nächsten wartenden auf. Die Werte sind mindestens das Doppelte der am 2026-12-26 mit drei Geräten je Lauf gemessenen Dauer. Der große bekam mehr Reserve, weil er mit fünf Geräten und geteilten Listen länger dauert. Verworfen: weniger Startwerte (prüft weniger) und mehr Jobs (belegt noch mehr Runner gleichzeitig). |
| Lasttests nie in der CI | Ein Lauf dauert lange, und auf geteilten Runnern entstünden keine vergleichbaren Werte; Messwerte gehören ohnehin ins BackOffice ([sync.md](sync.md#lasttests)). |
| Gepatchte transitive Pakete im Backend per direkter `PackageReference` statt `CentralPackageTransitivePinningEnabled` | Transitive Pinning pinnte jede Version aus `Directory.Packages.props` in allen Projekten, nicht nur das betroffene Paket. |
