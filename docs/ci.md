# CI

Auslieferung von `main`: `deploy-backend.yml` ([azure.md](azure.md)), parallel `deliver-app.yml` nach TestFlight ([apple.md](apple.md#upload-nach-testflight)) und Google Play ([google-play.md](google-play.md#upload-nach-google-play)) sowie `deploy-widgetbook.yml` auf GitHub Pages ([Widgetbook](#widgetbook)).

Lokale Checks (Befehle in [AGENTS.md](../AGENTS.md#ci)):

- `dotnet test` braucht Docker, Node aus `src/auth/.nvmrc` (die AppHost-Tests starten `auth`, Aspire führt davor `npm install` in `src/auth` aus) und beim ersten Build Netzwerk für `dnx aspire.cli` (sonst ASPIRE009). Die AppHost-Tests bauen außerdem das Image der Website aus `src/website/Dockerfile` (Docker-Build mit `npm ci`, braucht beim ersten Lauf Netzwerk).
- `dotnet restore` meldet neue Advisories nur mit `--force`.
- Das Widgetbook braucht zuerst die generierten Dateien der App (`build_runner` in `src/app`), seine eigenen kommen danach. In Git Bash wandelt MSYS `--base-href /MurmliV2/` in einen Windows-Pfad um, solange nicht `MSYS_NO_PATHCONV=1` davorsteht (PowerShell und die Linux-CI sind nicht betroffen).

Lasttests laufen nie in der CI ([#137](https://github.com/Murmli/MurmliV2/issues/137), [sync.md](sync.md#lasttests)); die Simulation läuft derzeit nicht in der CI, ob ein kleiner fester Satz mitläuft, entscheidet [#136](https://github.com/Murmli/MurmliV2/issues/136) nach der Laufzeit.

## App

- Das R8-Mapping lädt das Sentry Android Gradle Plugin schon im Build, nur mit der Gradle-Property `sentryUploadProguardMapping` (gesetzt per `ORG_GRADLE_PROJECT_sentryUploadProguardMapping`). Ohne sie bleibt es im Dry-Run und bettet nur die UUID des Mappings in die App ein. Dart-Symbole und native Debug-Dateien lädt danach `dart run sentry_dart_plugin`.
- Bytecode ändert das Gradle-Plugin nur über die standardmäßig aktive `runtimeOptimizations`: Sie ersetzt in zwei Klassen des Sentry-SDK Prüfungen zur Laufzeit (verfügbare Klassen, Manifest-Metadaten) durch Werte aus dem Build.
- Release und Dist: Die Apps melden den Release `<ID>@<Version>+<Build>` ihres Builds (`development` mit `de.murmli.app.dev`). Der Abschnitt `sentry:` der `pubspec.yaml` nennt nur `de.murmli.app` mit Version und Build-Nummer der `pubspec.yaml` und gilt nur ohne `SENTRY_RELEASE`. Die CI übergibt deshalb `SENTRY_RELEASE` und `SENTRY_DIST` (`<Build>`) der gebauten App: iOS aus der `Info.plist` des Archivs, Android per bundletool aus dem Manifest des App-Bundles ([google-play.md](google-play.md#build-in-der-ci)). Ohne Commit-Zuordnung (`commits: false`), sie bräuchte eine Repository-Integration in Sentry.
- `SENTRY_AUTH_TOKEN` ist ein Organisations-Token (enthält Organisation und Region) und liegt nur im Environment `development`. Environment-Secrets erreichen nur Jobs, die das Environment nennen, `ci.yml` muss das Secret trotzdem namentlich an `build-app.yml` durchreichen. Ein fehlendes Secret käme als leerer String an, den `sentry_dart_plugin` erst beim Upload ablehnt, deshalb prüft der Job es vor dem Build.
- `vulnerability-scan.yml` scannt `src/app` rekursiv und damit auch `Gemfile.lock`: fastlane läuft in der CI mit den Apple-Secrets und dem Schlüssel für Google Play ([google-play.md](google-play.md#secrets)).

## Widgetbook

- `.github/actions/setup-widgetbook` ruft `setup-app` auf (Flutter aus `src/app/.fvmrc`, `pub get --enforce-lockfile` und build_runner der App), danach `pub get --enforce-lockfile` und build_runner in `src/widgetbook` ([app.md](app.md#widgetbook)).
- Jobs `Widgetbook` in `lint.yml` (Lockfile-Prüfung `tool/check_lockfiles.dart`, Format, Analyze), `test.yml` (`flutter test`) und `vulnerability-scan.yml` (OSV-Scanner über `src/widgetbook`).
- Der Scan mit `--recursive src/widgetbook` deckt auch `tool/review/package-lock.json` des Review-Werkzeugs ab; Ignores dafür stehen in `src/widgetbook/tool/review/osv-scanner.toml` (nur bei einem Fund angelegt), denn der Scanner liest sie nur aus dem Ordner der gescannten Lockfile. Das Werkzeug und sein `npm run check` laufen nicht in der CI, Format und Analyze des Widgetbooks erfassen nur seine Dart-Dateien unter `tool/review/` ([app.md](app.md#durchsicht-des-widgetbooks)).
- `build-widgetbook.yml` baut das Widgetbook als Release-Web-App mit dem Base-Href der Pages-Adresse (aus dem Repository-Namen), ohne Flavor. Nur mit dem Input `publish`, den `ci.yml` nur bei Push auf `main` setzt, lädt der Job `Web` danach `src/widgetbook/build/web` per `actions/upload-pages-artifact` als Artifact `github-pages` hoch; Pull Requests veröffentlichen nichts. Das Artifact bleibt nach dem Standard der Action einen Tag erhalten: Ein späteres „Re-run failed jobs“ des Deploys scheitert dann, und erst der nächste Push auf `main` veröffentlicht wieder. `deploy-backend`, `deliver-app` und `deploy-widgetbook` warten in `ci.yml` auf den Job.
- `deploy-widgetbook.yml` veröffentlicht dieses Artifact im Job `Pages` per `actions/deploy-pages` in die Umgebung `github-pages`, deren `url` die `page_url` des Deploys ist (https://murmli.github.io/MurmliV2/); der Job hat keinen Checkout und der Workflow keinen eigenen Auslöser. Die feste Gruppe `pages` des Jobs mit `cancel-in-progress: false` lässt einen laufenden Deploy zu Ende laufen, ein wartender wird vom nächsten wartenden ersetzt: Bei drei oder mehr schnellen Pushes fällt ein mittlerer Deploy als abgebrochen aus, online kommt der neueste. Sonst serialisiert nichts die Läufe auf `main`, denn die Gruppe von `ci.yml` enthält bei Push die `run_id` und ist je Lauf eigen. Ein älterer Lauf, der seinen Deploy erst nach einem neueren erreicht, oder ein von Hand wiederholter älterer Lauf veröffentlicht deshalb seinen älteren Stand, bis der nächste Push auf `main` ihn ersetzt. Pages mit der Quelle „GitHub Actions“ und die Beschränkung der Umgebung `github-pages` auf `main` richtet nur ein Mensch ein; fehlen sie, scheitert der Deploy.
- Die Seite trägt `<meta name="robots" content="noindex">` in `src/widgetbook/web/index.html` ([Entscheidungen](#entscheidungen)).

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| `main` geschützt, Ready for review und Merge nur durch einen Menschen | Jeder Merge auf `main` deployt Dev. |
| Concurrency nur in `ci.yml` | In Called Workflows blockiert oder cancelt sie den Caller. |
| Gruppe `deploy-dev` am Job, ohne Cancel | Ein Abbruch bräche laufende ARM-Deployments ab. |
| Keine Gruppe am aufrufenden `deploy-backend`-Job | Sonst wartet der Deploy auf eine Sperre, die sein eigener Caller hält. |
| Gruppe `google-play-upload` am Android-Job von `deliver-app.yml`, ohne Cancel | Gleichzeitige Uploads nach Google Play scheitern gegenseitig ([google-play.md](google-play.md#entscheidungen)). |
| Gruppe `pages` am Job `Pages` von `deploy-widgetbook.yml`, ohne Cancel | Ein Abbruch ließe einen halb veröffentlichten Stand stehen. Ein wartender Deploy wird vom nächsten wartenden ersetzt, online kommt so der neueste Stand. |
| Keine Gruppe am aufrufenden `deploy-widgetbook`-Job | Sonst wartet der Deploy auf eine Sperre, die sein eigener Caller hält. |
| Pages-Artifact nur mit dem Input `publish`, kein zweiter Build zum Veröffentlichen | Online steht genau der Build, den der Lauf geprüft hat. Verworfen: ein Deploy-Workflow, der selbst neu baut. |
| Kein `workflow_dispatch` am Deploy-Workflow | Ein zweiter Weg zum Deploy bräuchte einen eigenen Build. Neu veröffentlicht der nächste Push, nach einem gescheiterten Deploy ein „Re-run failed jobs“ durch einen Menschen. |
| Pages-Deploy ohne Schalter und ohne `continue-on-error` | Ein gescheiterter Deploy, etwa ohne aktivierte Pages, soll den Lauf rot machen wie Upload-Fehler. Backend-Deploy und Auslieferung hängen nicht von ihm ab. |
| `deploy-widgetbook` wartet auf alle fünf Checks und läuft bei jedem Push auf `main` | Online steht nur ein Stand, der komplett grün war, wie bei `deploy-backend` und `deliver-app`. Verworfen: nur `build-widgetbook` abwarten (ein roter Stand könnte online gehen) und eine Pfad-Erkennung (eine zusätzliche Action für wenig Ersparnis). |
| Kein `actions/configure-pages` | Der Base-Href kommt schon aus dem Repository-Namen; Upload und Deploy brauchen die Action nicht. |
| `noindex` als Meta-Tag statt `robots.txt` | Das Widgetbook ist ein Werkzeug fürs Team, kein Produktauftritt. Eine `robots.txt` liest eine Suchmaschine nur an der Wurzel der Domain, bei einer Projektseite also nie. |
| Backend-Formatierung nur mit `dotnet format` (ohne `.editorconfig`) | Verworfen (2026-11-14): CSharpier bricht Argumente nur nach Zeilenbreite um und widerspricht dem vollen `dotnet format`. ReSharper `jb cleanupcode` erzwingt ein Argument pro Zeile, verlängert den Code aber stark, ist 190 MB groß, proprietär und ohne Prüfmodus. `dotnet format` kann Argumentlisten weder umbrechen noch prüfen. |
| `setup-widgetbook` ruft `setup-app` auf, statt es zu erweitern | Jeder App-Job löste sonst ein zweites Paket auf. |
| Der Repository-Name erreicht den Build-Schritt des Widgetbooks nur über `env` | So steht kein Ausdruck im `run`-Text. |
| osv-scanner-action auf exakter Version | Die Action hat keinen gleitenden Major-Tag. |
| `tsc --noEmit` mit dem Stub `src/auth/src/types/bun-sqlite.d.ts` statt `skipLibCheck` | Better Auths Typen importieren `bun:sqlite`, ohne Stub scheitert `tsc`. `skipLibCheck` machte die Option `database` still zu `any`. |
| Symbole nur aus der CI bei Push auf `main` | Symbole passen nur zu dem Build, aus dem sie stammen. Das Token bleibt aus Pull Requests und lokalen Umgebungen heraus. |
| Kein `--obfuscate` | `--split-debug-info` reicht für lesbare Stacktraces. Laut Flutter lieferten mit Obfuscation `runtimeType` und `Enum.toString()` verschleierte Namen, und Issue-Titel bräuchten die Obfuscation-Map. |
| R8-Mapping über das Sentry Android Gradle Plugin | Das Android-SDK ordnet das Mapping über eine UUID in den Assets der App zu, die das Plugin vor R8 erzeugt. `sentry_dart_plugin` lädt keine Mappings hoch. |
| Upload-Fehler lassen den Job scheitern | Fehlende Symbole sollen auffallen, auch um den Preis eines blockierten Deploys. |
| Environment mit `deployment: false` | Build- und Upload-Jobs deployen nichts, Deployments nach `development` stammen nur aus `deploy-backend.yml`. |
| Backend-Job mit `timeout-minutes: 20` | Die Tests des Abgleichs mit gleichzeitigen Anfragen können bei einem Fehler hängen; ohne Timeout liefe der Job bis zum Standard von 6 Stunden. |
| Widgetbook-Jobs mit `timeout-minutes` 20 (`Web`) und 10 (`Pages`) | Ein hängender Build oder Deploy liefe sonst bis zum Standard von 6 Stunden und hielte die feste Gruppe `pages` besetzt. |
| Lasttests nie in der CI | Ein Lauf dauert lange, und auf geteilten Runnern entstünden keine vergleichbaren Werte; Messwerte gehören ohnehin ins BackOffice ([sync.md](sync.md#lasttests)). |
| Gepatchte transitive Pakete im Backend per direkter `PackageReference` statt `CentralPackageTransitivePinningEnabled` | Transitive Pinning pinnte jede Version aus `Directory.Packages.props` in allen Projekten, nicht nur das betroffene Paket. |
