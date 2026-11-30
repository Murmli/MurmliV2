# App

Flutter-App in `src/app`, Pfade relativ dazu. Siehe [apple.md](apple.md), [google-play.md](google-play.md), [ci.md](ci.md#app).

## Flavors

| Flavor | ID (iOS, Android) | Name | API | `auth` |
| --- | --- | --- | --- | --- |
| `local` | `de.murmli.app.dev` | Murmli Dev | `http://localhost:5020`, Android-Emulator `http://10.0.2.2:5020` | `http://localhost:5021`, Android-Emulator `http://10.0.2.2:5021` |
| `development` | `de.murmli.app.dev` | Murmli Dev | `https://api.dev.murmli.de` | `https://id.dev.murmli.de` |
| `production` | `de.murmli.app` | Murmli | – | – |

- Gemeinsame ID: `local` und `development` nicht nebeneinander installierbar, `production` schon.
- `local` braucht `aspire run` ([AGENTS.md](../AGENTS.md#aspire-und-azure)), nur für Simulator bzw. Emulator, Geräte nutzen `development`.
- Ab targetSdk 37 (Android 17, heute Flutters Standard 36) braucht `local` für `10.0.2.2` die [Local network permission](https://developer.android.com/privacy-and-security/local-network-permission).
- `development` nutzt `api.dev.murmli.de` und `id.dev.murmli.de`, nach einer Neuanlage der Container-Apps-Umgebung brauchen beide die Schritte aus [azure.md](azure.md#custom-domain).
- `production` hat bis zum Release weder Adressen noch Google-Client (`_googleServerClientIdOf`), Lesen wirft `UnimplementedError` (gewollt ungeprüft bei Start und Build).
- Flavor-Namen klein und ohne `-`, weil Flutter auf iOS den Teil nach `-` im Configuration-Namen nimmt und `flavorProvider` per `byName` auf `Flavor` abbildet.

## Starten und Bauen

- Xcode-Scheme `Runner` hat keinen Flavor: `appFlavor` käme aus der zuletzt von der CLI geschriebenen, meist leeren `ios/Flutter/Generated.xcconfig` (`flavorProvider` wirft beim Start `StateError`).
- Nur Swift Package Manager. CocoaPods-Plugins bräuchten im Podfile die Zuordnung jeder Flavor-Configuration (`'Debug-local' => :debug`, `'Profile-local' => :release`, `'Release-local' => :release`).

## Icons und Splash

Launcher-Icons und Splash erzeugt [flutter_adaptive_studio](https://pub.dev/packages/flutter_adaptive_studio) aus `flutter_adaptive_studio.yaml`. Die erzeugten Dateien unter `android/` und `ios/` sind committet und werden nie von Hand geändert.

| Flavor | Icon-Hintergrund | Android | iOS |
| --- | --- | --- | --- |
| `production` | `#f57f17` | `src/main/res` (Rückfall für alle Flavors) | `AppIcon` (auch `Debug`, `Release`, `Profile`) |
| `development` | `#1e88e5` | `src/development/res` | `AppIcon-development` |
| `local` | `#e53935` | `src/local/res` | `AppIcon-local` |

- Quellen in `assets/icons/`: `murmli_icon_foreground.svg` (weißer Hamster mit echten Löchern, transparent) für Vordergrund, Monochrom (Android 13), iOS hell und getönt sowie Splash, `murmli_icon_dark_<flavor>.svg` für iOS 18 dunkel. Beide aus `murmli_icon.vectorcraft` (VectorCraft) exportiert, SVG ohne `<style>` (verwirft das Tool still).
- Jeder `<path>` der Quellen bleibt unter 32.767 Zeichen (derzeit Hut, Hutband, Körper samt Löchern): Längere `pathData` ersetzt aapt2 still durch `STRING_TOO_LARGE`, Android zeigt dann für Icon und Splash sein Standard-Icon (Raster mit Android-Kopf). Prüfen per `aapt2 dump xmltree --file res/drawable/ic_launcher_foreground.xml <apk>`.
- Splash: Orange mit weißem Hamster auf Android und iOS, für alle Flavors gleich (Flavor-Einträge mit `splash: null` unter `android` und `ios`).

Neu erzeugen (in `src/app`, nach Änderungen an Config oder Quellen):

```sh
fvm dart run flutter_adaptive_studio doctor
fvm dart run flutter_adaptive_studio generate
fvm dart run flutter_adaptive_studio generate --flavor local
fvm dart run flutter_adaptive_studio generate --flavor development
rm lib/fas_splash.g.dart ios/Runner.xcodeproj/project.pbxproj.bak
```

- dev_dependency mit fester Version (ohne `^`): nur gezielt erhöhen und dann die Ausgabe prüfen, das Paket ändert sich schnell.
- Ohne `--flavor` schreibt das Tool nach `src/main` bzw. `AppIcon`, ein Flavor-Lauf nur in seinen Overlay bzw. `AppIcon-<flavor>` samt `project.pbxproj`.
- `lib/fas_splash.g.dart` (In-App-Splash, ungenutzt) entsteht bei jedem Lauf mit Splash, `project.pbxproj.bak` bei jedem Flavor-Lauf: beide löschen.
- Optional `fvm dart run flutter_adaptive_studio preview` für eine Vorschau der Masken, schreibt `flutter_adaptive_studio/preview/icon_preview.html`, danach den Ordner löschen.
- Fallen Quellen oder Optionen weg, löscht das Tool nicht alles: vorher zurücksetzen (im Repo-Root `git restore --staged --worktree -- src/app/android src/app/ios` und `git clean -fd -- src/app/android src/app/ios`, löscht auch ungetrackte Nicht-Icon-Dateien dort).
- `FileSystemException` mit errno 1224: Ein anderer Prozess (meist VS Code) hält eine erzeugte Datei offen, schließen und wiederholen.
- Neuer Flavor: Eintrag unter `flavors` (mit `play_store: false` und `splash: null` unter `android` und `ios`) und `generate --flavor <flavor>`.

## API-Zugriff

- `AccessTokenInterceptor` setzt das JWT (`SignedInAccount.accessToken`) nur bei Requests an die `origin` der eigenen API. Erneuert wird 1 Minute vor Ablauf, die Gültigkeit (`exp` minus `iat`) zählt ab Empfang. Parallele Requests teilen eine Erneuerung.
- Antwortet die API mit 401, erneuert der Interceptor das JWT und wiederholt den Request einmal. Ohne Session (nie angemeldet oder `auth` lehnt die Session mit 401 ab, dann ist der Nutzer abgemeldet) bricht er Requests ohne Fehlerdialog ab (`DioExceptionType.cancel`). Ist `auth` nicht erreichbar, scheitert der Request mit Fehlerdialog, die Session bleibt. Der Request erreicht die API dann nie: Zum Support-Code gibt es keinen Trace im Backend, nur die Logzeile der App.
- Wiederholt wird nur unter der Session, die das abgelehnte JWT ausgestellt hat (`SignedInAccount` merkt sich die JWTs der laufenden Session). Lehnt die API einen Request ab, der vor einem Abmelden oder Kontowechsel losging, bricht der Interceptor ihn ab (`DioExceptionType.cancel`), statt ihn mit dem JWT der neuen Session zu wiederholen.
- Pfade ab `/`, da dio sie als Text an die `baseUrl` (ohne `/` am Ende) hängt: sonst falscher Host (`development`) bzw. ungültiger Port (`local`). Volle URLs ignorieren die `baseUrl`, daher `origin`- statt Instanz-Vergleich.
- `ApiTraceInterceptor` gibt nur Requests an die eigene API einen neuen `traceparent`, auch bei geteilter Instanz. Die API setzt ihn fort ([telemetry.md](telemetry.md#entscheidungen)).
- Request-Logs ohne Bodies (Gesundheitsdaten), Header (Token) und Query (Nutzereingaben). Den `DioException`-Text, den `main.dart` und Sentry melden, ersetzt `ApiTraceInterceptor` durch seine Logzeile: dios Text kann URL samt Query (`HttpException`) oder Body-Teile (`FormatException`) enthalten.
- Fehlerdialog (`ApiErrorDialogListener`): höchstens einer gleichzeitig, keiner bei Abbruch per `CancelToken`, unsichtbarer App oder fehlendem Navigator (auch nicht nachträglich). Aufrufer erhalten den Fehler trotzdem.
- Requests im Hintergrund, etwa der Abgleich, setzen `extra: {unreportedFailureKey: true}` (`api_client_provider.dart`): Ihr Fehler bekommt keinen Fehlerdialog, geloggt wird er trotzdem.
- dio ruft auch `onError` in Interceptor-Reihenfolge auf, `handler.resolve` überspringt die folgenden: Als erster loggt `ApiTraceInterceptor` jeden Request, als letzte lässt die Meldung an `failedApiRequestTraceIdProvider` selbst behobene Fehler ohne Dialog.
- `android.permission.INTERNET` im Haupt-Manifest gibt Release-Builds Netz, Flutters Vorlagen-Kopien unter `debug` und `profile` bleiben.

## Lebenszyklus und Netz

- Ob die App im Vordergrund ist, liefert `appForegroundProvider` (`lib/app/core/lifecycle/app_foreground_provider.dart`) aus einem `AppLifecycleListener`: `resumed` und `inactive` (etwa Kontrollzentrum oder Anruf) gelten als Vordergrund, `hidden`, `paused` und `detached` als Hintergrund, ohne bekannten Zustand Vordergrund. `ApiErrorDialogListener` prüft die Sichtbarkeit beim Anzeigen weiter direkt.
- Den Netzstatus liefert `networkAvailableProvider` (`lib/app/core/network/network_available_provider.dart`) aus `connectivity_plus`: `true`, solange das System irgendein Netz meldet, und bis zur ersten Meldung. Den Anfangszustand liest er per `checkConnectivity`, weil Android ohne Netz beim Start nichts meldet; eine Meldung aus dem Strom gewinnt. Der Status ist nur ein Hinweis (ein WLAN hinter einem Captive Portal gilt als Netz), maßgeblich bleibt, ob Requests gelingen; kein Request wartet auf ihn. `connectivity_plus` braucht keine Einrichtung im Projekt: Die Berechtigung `ACCESS_NETWORK_STATE` bringt das Plugin in seinem Android-Manifest mit, iOS braucht nichts.
- Der Abgleich nutzt beide ([sync.md](sync.md#steuerung-der-runden)). Tests überschreiben die Provider per `overrideWithBuild` und setzen `state`, nie über Plattform-Channels; `appForegroundProvider` selbst prüft ein Widget-Test, der Zustände per `changeLifecycleState` (`test/helpers/lifecycle.dart`) sendet.

## Anmeldung

Die Onboarding-Seite ist die Anmeldeseite (kein Onboarding-Flag), Optionen je Flavor und Plattform (`SignInOptions`):

- `local`: nur E-Mail und Passwort, Test-Nutzer: [authentication.md](authentication.md#nutzer-anlegen).
- `development`, `production`: Apple nur auf iOS (`SignInWithAppleButton`), Google nur auf Android (eigener Button, [Entscheidungen](#entscheidungen)), kein Formular.

Ablauf: [authentication.md](authentication.md#anmeldung). `signedInAccountProvider` hält das Konto, ohne Konto leitet `SignInGuard` jede geschützte Route zur Onboarding-Seite.

- Apple bekommt den SHA-256 eines zufälligen Nonce, `auth` den rohen.
- Google: nativer Dialog des Button-Ablaufs (`GetSignInWithGoogleOption`, nicht Bottom Sheet), Initialisierung einmal pro Prozess.
- Abbruch im Dialog von Apple oder Google zeigt nichts. Bei Google kommt auch ein falscher SHA-1 oder Paketname (etwa jeder Debug-Build) nach der Kontoauswahl als Abbruch an, für das Plugin ununterscheidbar vom Nutzer-Abbruch ([authentication.md](authentication.md#sign-in-with-google)).
- Die Anmeldung überdauert Neustarts in genau einem Eintrag `session` im Secure Storage (`flutter_secure_storage`) mit Session-Token und Konto-Id. Auf iOS mit `first_unlock_this_device`: Spätere Hintergrundarbeit kann ihn nach dem ersten Entsperren lesen, `_this_device` hält ihn aus Backups. Das JWT liegt nur im Speicher.
- Installationsmarke `installed` in den SharedPreferences: Fehlt sie, leert `restore()` den Secure Storage, weil die iOS-Keychain eine Deinstallation überdauert.
- Android: Der Keystore-Schlüssel kommt nie ins Auto Backup. Nach einer Wiederherstellung löscht `resetOnError` die unlesbaren Daten, der Nutzer ist abgemeldet.
- `main.dart` ruft `restore()` ohne Netz auf, die Session prüft danach eine JWT-Anfrage im Hintergrund. Lehnt `auth` sie mit 401 ab, ist der Nutzer abgemeldet (kurz sichtbare Startseite möglich), andere Fehler lassen ihn angemeldet. So öffnet die App auch offline und während des Kaltstarts von `auth`.
- Scheitert die Anmeldung, nachdem `auth` die Session angelegt hat (JWT, `/v1/users/me` oder Secure Storage), beendet die App sie im Hintergrund bei `auth` (`POST /api/auth/sign-out`), Fehler dabei nur im Log.
- Abmelden (Einstellungen › Konto) beendet zuerst die Session bei `auth` (`POST /api/auth/sign-out` mit dem Session-Token). Ist `auth` nicht erreichbar, bestätigt der Nutzer das Abmelden nur auf dem Gerät, die Session am Server läuft dann nach 30 Tagen ohne Nutzung ab. Kann das Gerät die gespeicherte Session weder löschen noch überschreiben, scheitert das Abmelden nur auf dem Gerät mit einem Popup und der Nutzer bleibt angemeldet.
- Konto löschen (Einstellungen › Konto, `AccountActions.delete`) fragt nach einer Bestätigung und sendet `DELETE /v1/users/me`, die Löschung im Backend beendet auch die Sessions bei `auth`. Danach beendet die App die Session wie beim Abmelden, entfernt alle Daten vom Gerät und zeigt auf iOS den Hinweis zu Sign in with Apple (siehe unten). Scheitert der Request, zeigt `apiClientProvider` den allgemeinen Fehlerdialog, der Nutzer bleibt angemeldet und kann es erneut versuchen.
- Auf dem Gerät bleiben die Sprache, der Schalter der Fehlerberichte (die zuletzt gültigen Werte, auch aus dem Konto) und die Installationsmarke (`_preferenceKeysKeptAfterDeletion`): Sprache und Fehlerberichte gelten auch vor der Anmeldung, ein abgeschaltetes Gerät sendet danach nicht wieder Berichte ([sync.md](sync.md#einstellungen-in-der-app)); die Marke braucht `restore()`, um eine Neuinstallation zu erkennen und den Secure Storage zu leeren.
- Geht die Antwort auf die Löschung verloren, scheitert der erneute Versuch an der Token-Erneuerung: `auth` lehnt die Session mit 401 ab, die Session endet und die App entfernt die Daten vom Gerät wie nach einer erfolgreichen Löschung (`AccountDeletionResult.sessionEnded`).
- Entscheidung: Ein 401 beim Start (`_checkRestoredSession`) meldet nur ab und lässt die Daten auf dem Gerät, weil sich dort ein gelöschtes Konto nicht von einer abgelaufenen Session unterscheiden lässt.
- Nach der Löschung zeigt die App auf iOS außerhalb von `local` immer den Hinweis, die Verbindung zu Sign in with Apple in den iPhone-Einstellungen zu trennen (`AppleDisconnectNoticeListener`, über der Onboarding-Seite), weil Better Auth das Token bei Apple derzeit nie widerruft. [#51](https://github.com/Murmli/MurmliV2/issues/51) stellt ihn auf ein Feld der Antwort um, das einen gescheiterten Widerruf meldet.
- Ein Listener in `MurmliApp` führt bei jedem Wechsel von angemeldet zu abgemeldet von jeder Seite zur Onboarding-Seite.
- Sign in with Apple braucht ein Gerät mit Apple Account mit Zwei-Faktor-Authentifizierung, im Simulator unzuverlässig (Apple-Feedback FB25318712).
- Offen bis zum Release: `sign_in_with_apple` 8.2.0 scheitert auf dem iPad mit Fehler 1000 ([aboutyou/dart_packages#489](https://github.com/aboutyou/dart_packages/issues/489)).

## Lokale Datenbank

- drift (`drift_flutter`), eine Datenbank `AppDatabase` (`src/app/lib/app/core/database/app_database.dart`), nur über `appDatabaseProvider`. Die Datei `murmli.sqlite` liegt im Ordner `local-data` des Application-Support-Verzeichnisses.
- `local-data` ist von den Sicherungen des Systems ausgenommen: auf Android per `res/xml/backup_rules.xml` (bis Android 11) und `res/xml/data_extraction_rules.xml` (Cloud-Sicherung und Gerätewechsel), auf iOS per `isExcludedFromBackup`, gesetzt über den Channel `de.murmli.app/backup` aus `AppDelegate.swift` bei jedem Öffnen. Scheitert das auf iOS, öffnet die Datenbank trotzdem, mit Warnung im Log. Die Daten gehören zum angemeldeten Konto und kommen später vom Server.
- Alle Tabellen liegen unter `src/app/lib/app/core/database/tables/`, auch die eines Features (`core/database` importiert nichts aus `features/`). Zeilenklassen heißen `<Name>Row` (`@DataClassName`), damit sie nicht mit den Domänenmodellen kollidieren. Fremdschlüssel gelten (`PRAGMA foreign_keys = ON` in `beforeOpen`).
- Tabellen des Abgleichs (`tables/sync_tables.dart`): `sync_commands` (Warteschlange), `sync_states` (eine Zeile mit `id` 1: Konto, Gerät, Token, Grenzen des Servers, `local_state_generation`), `sync_scopes`, `sync_members` und `sync_notices`. Sie schreibt nur der Sync-Kern ([sync.md](sync.md#kern-der-app)).
- Tabellen der Einstellungen des Kontos (`tables/account_settings_tables.dart`): `account_settings` (abgeglichen, eine Zeile im persönlichen Bereich) und lokal `account_settings_reconciliations` (Marke der Übernahme nach der Anmeldung), geschrieben nur von `AccountSettingsRepository` ([sync.md](sync.md#einstellungen-in-der-app)).
- Lokale Daten löscht nur der Sync-Kern (`SyncCore.adoptAccount`, [sync.md](sync.md#konto-der-app)): Ohne angemeldetes Konto leert er alle Tabellen (`allTables`) samt den Tabellen der Datentypen in einer Transaktion, beim Abmelden, beim Abmelden nur auf dem Gerät, bei einer von `auth` abgelehnten Session, nach 410 `account-gone` und beim Start ohne Anmeldung, ebenso vor dem Übernehmen der Daten eines anderen Kontos. Nur `local_state_generation` in `sync_states` überdauert, erhöht, damit eine Antwort auf eine Anfrage von vorher nicht mehr gilt. `main.dart` liest `syncCoreProvider` nach `restore()`, sonst löschte die erste Meldung ohne Konto die Daten eines angemeldeten Nutzers.
- IDs erzeugt `newUuid()` (`src/app/lib/app/core/identifiers/new_uuid.dart`, UUID v4 aus einem kryptografischen Zufallsgenerator) auf dem Gerät, damit der Abgleich sie ohne Umschlüsseln übernimmt.

### Schema-Versionen

- Jede Änderung an den Tabellen von `AppDatabase` bekommt eine neue `schemaVersion`. drift_dev hält den Stand jeder Version als Dump in `src/app/drift_schemas/app_database/drift_schema_v<n>.json` (Konfiguration in `build.yaml`). Version 1 sind die Tabellen der Einkaufsliste, Version 2 ergänzt die Tabellen des Abgleichs, Version 3 die Spalte `changed_by` der Artikel, Version 4 ersetzt die lokale Tabelle `shopping_category_positions` durch die abgeglichene `shopping_category_orders` (gespeicherte Reihenfolgen gehen dabei verloren, [Entscheidungen](#entscheidungen)), Version 5 ergänzt `account_settings` und `account_settings_reconciliations` und setzt `first_sync_completed` zurück, damit die Übernahme der Einstellungen auf den vollständigen Stand mit dem neuen Datentyp wartet ([sync.md](sync.md#entscheidungen)). Version 6 entfernt die vier Tabellen der Einkaufsliste (`shopping_lists`, `shopping_list_items`, `shopping_list_item_recipes`, `shopping_category_orders`); lokale Listen, Artikel, Kategorie-Reihenfolgen und Rezeptanteile gehen dabei verloren, Listen, Artikel und Reihenfolge holt erst der vollständige Stand nach dem Neubau der Liste vom Server zurück ([sync.md](sync.md#einkaufsliste-in-der-app)).
- Ablauf: Tabellen ändern, `schemaVersion` erhöhen, `fvm dart run drift_dev make-migrations`, den Step in `migrationSteps` schreiben, den Test mit Daten in `test/drift/app_database/migration_test.dart` ergänzen, `fvm flutter test test/drift test/app/core/database` ausführen. Commit samt Dump, `lib/app/core/database/app_database.steps.dart` und allem unter `test/drift/` (Ausgabe des Generators, nie von Hand ändern; nur `migration_test.dart` schreibt er einmalig und lässt es danach in Ruhe, Tests mit Daten gehören dort hinein).
- `onUpgrade` in `AppDatabase` folgt für `from < to` dem Ablauf der [drift-Doku](https://drift.simonbinder.eu/migrations/): `PRAGMA foreign_keys = OFF`, `migrator.runMigrationSteps` mit `migrationSteps(from1To2: …, …)` und je Step einer Transaktion, danach muss `PRAGMA foreign_key_check` leer sein (sonst `StateError`, in jedem Build statt nur unter `kDebugMode`), dann `PRAGMA foreign_keys = ON`.
- Nach jedem Upgrade verwirft die Migration das Token des Abgleichs und erhöht `local_state_generation`: Die neue Version kann Datentypen oder Felder kennen, die das alte Token nie geholt hat, die nächste Runde holt deshalb einmal den vollständigen Stand. Beim Upgrade von Version 1 gibt es noch keine Zeile in `sync_states`. `test/app/core/database/app_database_test.dart` prüft Token und Generation auf dem Weg von Version 2 und von Version 5 zur neuesten.
- Die Warteschlange (`sync_commands`) übersteht jede Migration: Ein Step ändert oder löscht die Tabelle nie, ohne die wartenden Kommandos zu übernehmen.
- Downgrade (eine Datenbank einer höheren Version, etwa nach dem Wechsel auf einen älteren Build): Die Migration löscht alle Tabellen der Datei, auch die der neueren Version unbekannten, und legt das Schema neu an ([Entscheidungen](#entscheidungen)).
- Die CI (Job App in `lint.yml`) führt `make-migrations` aus und scheitert, wenn sich danach etwas unter `drift_schemas`, `test/drift` oder `lib/app/core/database` ändert oder neu entsteht (vergessener Dump). Geänderte Tabellen ohne neue `schemaVersion` lässt schon `make-migrations` scheitern, weil der Dump der Version abweicht.

## Einkaufsliste

Entschieden, noch nicht gebaut: der Neubau der Einkaufsliste gegen den unveränderten Sync-Vertrag ([#210](https://github.com/Murmli/MurmliV2/issues/210)) ([sync.md](sync.md#einkaufsliste-in-der-app)). Bis dahin zeigt der Tab „Liste“ wie Rezepte, Planer und Chat den `TabPlaceholder`, der Tab „Kalorien“ hat keine Beispielartikel mehr, und die lokale Datenbank hat seit Version 6 keine Tabellen der Liste ([Schema-Versionen](#schema-versionen)). Die Preference-Schlüssel `shopping_list_checked_expanded` und `last_opened_shopping_list_id` kommen unter denselben Namen zurück in `PreferenceKeys.all`; bis dahin bleiben Werte älterer Builds unsichtbar auf dem Gerät, auch nach der Kontolöschung. Die Kategorie-Icons unter `src/app/assets/icons/categories/` samt Eintrag in `pubspec.yaml` bleiben für den Neubau liegen. Der letzte Stand mit der alten Liste ist das Tag `shopping-list-before-rip-out`. Entfällt, sobald der Tab „Liste“ an die neue Liste angebunden ist.

## Absturzberichte (Sentry)

- Organisation `murmli` (EU, `de.sentry.io`), Projekt `app`. Nur Release- und Profile-Builds von `development` und `production` melden, Environment ist der Flavor. DSN pro Flavor im Code (kein Geheimnis).
- Opt-out: Schalter „Fehlerberichte senden“ (`CrashReportingSwitch`) auf der Onboarding-Seite unter den Knöpfen zum Anmelden, wirksam schon vor der ersten Anmeldung, und derselbe unter Einstellungen › Datenschutz. Er wird je Konto abgeglichen ([sync.md](sync.md#einstellungen-in-der-app)). Die Onboarding-Seite verteilt ihren Inhalt ohne `IntrinsicHeight` (`ConstrainedBox` mit Mindesthöhe und `MainAxisAlignment.spaceBetween`), weil `ListTile` seine intrinsische Höhe mit den Texten in voller Breite misst und der Schalter sonst überliefe.
- Fehler vor `CrashReporting.start()` in `main.dart` (nach Talker-Handlern und SharedPreferences) meldet Sentry nicht.
- `SentryFlutter.init` legt seine Handler vor die aus `main.dart` (ruft sie weiter auf), `Sentry.close()` setzt zurück.
- Ausschalten beendet Sentry samt nativen SDKs sofort und löscht ungesendete Berichte ([Entscheidungen](#entscheidungen)), Einschalten startet es neu.
- Wiedereingeschaltet meldet das Android-SDK den letzten ANR der vergangenen 90 Tage (`ApplicationExitInfo`), auch schon gemeldete oder aus der ausgeschalteten Zeit, da die Marke des zuletzt gemeldeten im gelöschten Cache lag.
- Fehler aus `FlutterError.onError` melden zusätzlich Kontext und Diagnose der `FlutterErrorDetails` (`flutter_error_details`), etwa `NetworkImage("<URL>")` mit voller URL.
- Nutzer: vor der Anmeldung die zufällige Installations-ID der nativen SDKs, danach die eigene Konto-Id, gesetzt von `CrashReporting` bei Änderungen von `signedInAccountProvider` und nach jedem Sentry-Start (`Sentry.close()` verwirft den Scope).
- Sitzungen (Release Health) auch ohne Fehler, neu bei jedem Sentry-Start und ab 30 Sekunden im Hintergrund.
- Probleme, die die App selbst behandelt, meldet `CrashReporter.reportProblem` als Exception `ReportedProblem` mit festem Text (beim Abgleich nur die Fälle aus [sync.md](sync.md#telemetrie-der-app), höchstens mit Datentyp, Kommandoart und Grund), nie als Nachricht oder Log.
- Support-Code: in Sentry `api_trace_id:<Support-Code>` suchen. Tag von `ApiTraceIdEventProcessor` für `DioException`s der eigenen API, auch in Riverpods `ProviderException`.

## UI-Baukasten

Die Datei nennt Orte, Regeln und die Dateien, die die Einzelheiten halten, nie deren Inhalt: Werte der Tokens stehen nur unter `ui_kit/foundations`, die Allowlist und die Ausnahmen der Prüfungen nur in den Tests unter `test/app/architecture/`.

- Ort und Aufbau: `src/app/lib/app/ui_kit/foundations` hält je Token-Gruppe eine Datei (`AppColors` als `ThemeExtension` für hell und dunkel, gelesen über `context.colors`, `AppTypography`, `AppSpacing` samt `AppRadius`, `AppMotion`). `app_theme.dart` setzt `ColorScheme`, `TextTheme` und die Component-Themes zusammen, jedes Component-Theme liegt in einer eigenen Datei unter `themes/` (`build<Komponente>Theme`, nie nach dem Klassennamen von `material_ui` benannt, sonst kollidiert der Name). Material-Widgets bekommen den Stil des Baukastens über die Component-Themes, selbst gezeichnete Elemente lesen die Token-Konstanten direkt.
- Quellen der Werte in dieser Reihenfolge: das Board „Design-Basis“, dann [#212](https://github.com/Murmli/MurmliV2/issues/212), und bis #212 entschieden ist die Werte des Tags `shopping-list-before-rip-out`, gelesen per `git show`, nie aus dem Arbeitsverzeichnis.
- Schalter und Textfeld folgen dem Board „Konto & Einstellungen“, soweit ein Component-Theme es ausdrücken kann: Der Schalter überschreibt nur die Farbe des Daumens im eingeschalteten Zustand und lässt alles andere beim Material-Standard, das Textfeld ist eine gefüllte Pille ohne sichtbaren Rand mit dem Label im Feld und derselben Gesamthöhe wie zuvor. Entschieden, noch nicht gebaut: Schatten, Label über dem Feld und die Schriftstärke des Eingabetexts kommen mit einer Feld-Komponente des Baukastens; entfällt, sobald es sie gibt.
- SnackBar, Aufklappmenü und der ausgeschaltete oder deaktivierte Schalter bleiben beim Material-Standard, bis [#212](https://github.com/Murmli/MurmliV2/issues/212) entschieden ist: Weder das Board noch die alte Liste haben dafür einen eigenen Stil.
- Entschieden, noch nicht gebaut: Komponenten unter `src/app/lib/app/ui_kit/components` ([#210](https://github.com/Murmli/MurmliV2/issues/210)); entfällt mit der ersten Komponente.
- Vier Prüfungen in `src/app/test/app/architecture/`, jede ein Test in `flutter test`:
  1. `ui_kit_import_boundary_test.dart`: Der Baukasten importiert nur eigene Dateien und was die Allowlist dieses Tests erlaubt, `foundations` nie `components`; `core/`, `features/` und `lib/i18n/` sind nie erlaubt.
  2. `riverpod_ref_boundary_test.dart`: Riverpod (`ref`, `WidgetRef`, `Ref`, Importe der Riverpod-Pakete) in Features nur unter `widgets/` und `providers/`; `views/` importiert weder `widgets/` noch `providers/` eines Features.
  3. `feature_timer_test.dart`: Keine eigenen Zeitgeber in Features (`Timer(`, `Timer.periodic(`, `Future.delayed(`).
  4. `file_length_test.dart`: Höchstens 250 Zeilen (wie `wc -l`) je nicht generierter Datei in Features und Baukasten.
- Ausnahmen nur mit Grund in der Ausnahmeliste des jeweiligen Tests. Bisher hat nur `file_length_test.dart` eine (`lineLimitExceptions`), sie meldet auch veraltete Einträge (Datei fehlt oder liegt nicht mehr über der Grenze). Die erste Ausnahme einer der anderen drei Prüfungen ergänzt dort eine Map derselben Form samt Grund.
- Entschieden, noch nicht gebaut: `lib/widgetbook` kommt mit dem Widgetbook in die Prüfung der Importe; entfällt mit dem Widgetbook.

## Tests

- Die Prüfungen aus [UI-Baukasten](#ui-baukasten) lesen den Quelltext unter `lib/` über `test/helpers/source_files.dart` (Kommentare und Strings geschwärzt, Imports aufgelöst) nur in `test`, nie in `testWidgets` (FakeAsync). Jede Prüfung ist eine reine Funktion über Pfad und Quelltext, die der Test einmal mit dem echten Baum (nicht leer abgesichert) und mit Quelltext-Beispielen als Strings aufruft, damit eine Prüfung nach einer Änderung nicht still grün bleibt.
- `flutter test` läuft im Debug-Modus ohne `--flavor` (für den Test des Standard-Flavors). Tests setzen `flavor` per `pumpApp` oder `createContainer`, `debugBuild` per `createContainer`, in `CrashReporting`-Tests immer, sonst bliebe der Start auch ohne den geprüften Grund aus.
- `createContainer` (auch in `pumpApp`) nutzt Talker ohne Konsolenausgabe (Logs über `history`). Sentry-Meldungen prüft `startRecordingSentry` (Sentry nur in Dart, Transport zeichnet Envelopes auf).
- `RecordingHttpClientAdapter` ersetzt in Tests den Adapter von `apiClientProvider` und `authClientProvider`. Nur der Test auf fehlende Sentry-Trace-Header nutzt dios echten Adapter mit `HttpOverrides` und `HttpServer` auf Loopback, sonst blieben im Adapter gesetzte Header (etwa von `sentry_dio`) unsichtbar.
- Widget-Tests hängen Erwartungen an Requests per `expectLater` vor `tester.pumpAndSettle()` an, warten danach: dios Timer laufen unter `FakeAsync` nur beim Pumpen. Direkt gewartet hängt der Test, danach angehängt wird der Fehler unbehandelt gemeldet.
- `FakeSignInWithApplePlatform` und `FakeGoogleSignInPlatform` (`installFakeGoogleSignIn`) ersetzen die Dialoge von Apple und Google direkt als `instance` der Plattform-Pakete, ohne eigene Hüllen (wären Test-only-Code). `pumpApp(signedInAccount:)` startet angemeldet über den Secure Storage samt `restore()` wie `main.dart` (mit `respondFromAuth` für die Session-Prüfung) und mit dem Zustand nach dem ersten abgeschlossenen Abgleich in `sync_states` samt persönlichem Bereich, damit der Sync-Kern Schreiben ohne Runde annimmt; `firstSyncCompleted: false` startet davor, `completeFirstSync` holt den Abgleich im laufenden Test nach. `createContainer(signedInAccount:)` setzt nur das Konto, `createContainer` meldet immer ein Netz (`networkAvailableProvider`, ohne das Plugin), Tests ändern es über dessen `state`. Den Secure Storage ersetzt `createContainer(secureStorage:)` per `FlutterSecureStorage.setMockInitialValues` in jedem Test, die übergebene Map muss veränderlich sein und zeigt das Gespeicherte, für einen Neustart dieselbe Map erneut übergeben. Requests an die API brauchen eine Session: `signIn` (`test/helpers/authentication.dart`) meldet per E-Mail an, danach setzt der Test seinen Adapter. Die Uhr ersetzt `clock` von `createContainer` (`appClockProvider`).
- `createContainer` (auch in `pumpApp`) gibt jedem Container eine eigene In-Memory-Datenbank (`NativeDatabase.memory()`), die er beim Entsorgen schließt. Eine per `database` übergebene Datenbank schließt der Test selbst, so überdauert sie einen Neustart mit neuem Container. In Widget-Tests laufen Zugriffe auf die Datenbank aus dem Test in `tester.runAsync`, je Aufruf des Repositorys ein eigenes `runAsync` mit anschließendem `pumpAndSettle` (mehrere Schreibvorgänge in einem hängen). Taps im UI brauchen kein `runAsync`.
- Zeitgeber außerhalb von Widget-Tests (etwa die Steuerung des Abgleichs) prüfen Tests in `fakeAsync` aus `fake_async`, mit `async.getClock(…)` als `clock` des Containers, damit `appClockProvider` und Zeitgeber derselben gestellten Zeit folgen.
- `flutter test` läuft als Android, plattformspezifische Widget-Tests setzen `variant: TargetPlatformVariant.only(...)`, das auch nach Fehlschlägen zurücksetzt.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Icons und Splash mit `flutter_adaptive_studio` statt `flutter_launcher_icons`, `icons_launcher` oder `flutter_native_splash` | SVG als Quelle mit Safe-Zone-Anpassung, ein 1024er-iOS-Icon samt iOS-18-Varianten, Flavor-Icons samt Xcode-Verdrahtung aus einer Datei. Verworfen (2026-11-21): `flutter_launcher_icons` (seit Juni 2025 kein Release), `icons_launcher` und `flutter_native_splash` (nur PNG). Risiko: junges Paket mit einem Maintainer. |
| `flutter_adaptive_studio` als dev_dependency mit fester Version statt global installiert | Version steht in `pubspec.yaml` und `pubspec.lock` und kommt mit `pub get`, ohne globale Installation, die zudem andere Projekte überschriebe. Dafür lösen seine Abhängigkeiten (`image`, `xml`, `yaml` u. a.) mit denen der App auf. |
| Flavor-Läufe mit `splash: null` und `play_store: false`, Basis mit `round: false` | Flavor-Läufe schrieben sonst den Splash redundant ins Overlay und das Play-Store-Icon nach `src/main` (zuletzt laufender Flavor gewinnt). `round: true` setzt `android:roundIcon` und schreibt dabei das ganze Manifest einzeilig neu, nötig nur für Android 7.1. |
| Flavor per `--flavor` (`appFlavor`) statt `--dart-define` | Ein Schalter für native Konfiguration und Dart, vergessenes `--dart-define` fiele still auf den Standard. |
| `local` über HTTP ohne Ausnahmen in App Transport Security oder Network Security Config | `dart:io` (dios Standard-Adapter) unterliegt keinem, die Engine setzt `may_insecurely_connect_to_all_domains` fest (Stand Flutter 3.50). Ausnahmen erst für nativen HTTP-Stack (WebView, `cupertino_http`, `cronet_http`), nur für `local`. |
| `local` über HTTP statt HTTPS | Verworfen (2026-11-17): bräuchte Aspires Entwicklerzertifikat (experimentelle API) in `auth` und API und Vertrauen in jedem Simulator und Emulator (`dart:io` ignoriert auf Android Nutzer-CAs) und deckte `10.0.2.2` nicht ab. |
| iOS-Configurations nach Flutters Doku dupliziert, `Runner`, `Debug`, `Release`, `Profile` bleiben | Umbenennen oder Löschen bricht `flutter logs` und `flutter create .`, Flutter-Migrationen folgen der Doku. |
| `local` und `development` teilen `de.murmli.app.dev` | CI baut `local` nie, eigene ID kostete App ID und App-Eintrag bei Apple sowie eine Play-Console-App. |
| Android-Emulator über `10.0.2.2` statt `adb reverse` | `adb reverse` geht bei jedem Emulator-Neustart verloren. |
| Keine Timeouts in `apiClientProvider` und `authClientProvider` | API und `auth` skalieren in Dev auf null, ein Timeout müsste den ungemessenen Kaltstart abdecken. Die Anmeldung zeigt bis zur Antwort Fortschritt. Ausnahme ([#126](https://github.com/Murmli/MurmliV2/issues/126)): `SyncCore` bricht jede Anfrage an `/v1/sync` nach 60 s selbst ab, sonst blockierte eine hängende Anfrage alle weiteren Runden; 60 s decken den Kaltstart ab, die Runde endet als `failed` und wird wiederholt. Dafür ein `CancelToken` mit Zeitgeber je Request statt `receiveTimeout`: dio misst `receiveTimeout` nur bis zum ersten und zwischen empfangenen Bytes, `Options` kennt kein `connectTimeout`, und beides wirkt erst im echten Adapter, also nicht in Tests. |
| `local` nur mit E-Mail und Passwort, direkt auf der Onboarding-Seite | Im Simulator ist Sign in with Apple unzuverlässig, Google bräuchte einen Android-Client pro Debug-Schlüssel jedes Entwicklers. Eine eigene Route kostete pro Start einen Tipp. |
| JWT vor Ablauf erneuern und zusätzlich einmal nach 401 wiederholen | Die Erneuerung vor Ablauf spart den abgelehnten Request, die Wiederholung fängt ab, was sie nicht sieht (etwa ein vorzeitig ungültiges JWT). Verworfen: nur eines von beiden. |
| Gültigkeit des JWT ab Empfang zählen | Eine falsch gehende Geräteuhr verschöbe den Vergleich mit `exp`. Verworfen: `exp` gegen die Geräteuhr. |
| JWT nur im Speicher, nur das Session-Token im Secure Storage | Das JWT läuft nach 15 Minuten ab und lässt sich aus der Session jederzeit neu holen. Verworfen: das JWT mitspeichern. |
| Session-Prüfung nach dem Start im Hintergrund | Die App öffnet ohne Netz und ohne auf den Kaltstart von `auth` zu warten, dafür ist bei abgelaufener Session kurz die Startseite sichtbar. Verworfen: im Splash auf die Prüfung warten. |
| Listener in `MurmliApp` führt nach dem Abmelden zur Onboarding-Seite | Greift bei Abmelden, Löschen und abgelaufener Session auf jeder Seite. Verworfen: `reevaluateListenable` von auto_route, es überspringt bereits aufgelöste Guards und wartet auf Animationen. |
| Abmelden nur auf dem Gerät erst nach Bestätigung, wenn `auth` nicht erreichbar ist | Der Nutzer erfährt, dass die Session am Server bis zu 30 Tage weiterläuft, und kann trotzdem abmelden. Verworfen: still nur auf dem Gerät abmelden, Abmelden ohne `auth` verweigern. |
| Installationsmarke leert den Secure Storage nach einer Neuinstallation | Die iOS-Keychain überdauert die Deinstallation. Verworfen: nach einer Neuinstallation auf iOS angemeldet bleiben. |
| Einfacher `Interceptor` mit einer geteilten Erneuerung statt `QueuedInterceptor` | `QueuedInterceptor` reiht alle Requests hintereinander, nicht nur die Erneuerung. |
| Logzeile als Fehler auch bei 401 mit erfolgreicher Wiederholung | Beabsichtigt: `ApiTraceInterceptor` loggt jeden Request vor dem `AccessTokenInterceptor`, so bleibt die Wiederholung im Log sichtbar. Ein Fehlerdialog erscheint nur, wenn auch die Wiederholung scheitert, und dann einmal. |
| Google-Button nach Googles Vorlage statt im Theme-Stil | Die [Branding-Richtlinien](https://developers.google.com/identity/branding-guidelines) schreiben Farben, Schrift und Maße vor. Im Spielraum: Pill wie übrige Buttons statt rechteckig, volle Breite, im Dark Mode „G“ direkt auf dunkler Fläche. Google Sans: offizielle Variable Font aus google/fonts, rund 5 MB, ohne Subsetting. |
| Nur `google_sign_in_android` samt `google_sign_in_platform_interface` statt `google_sign_in` | `google_sign_in` linkte über `google_sign_in_ios` das GoogleSignIn-SDK in die iOS-App (dort nur Apple). Daher direkt `GoogleSignInPlatform.instance`, auf iOS ein nie aufgerufener Platzhalter. Für Google auf iOS ([authentication.md](authentication.md#entscheidungen)) zu `google_sign_in` wechseln, der Test-Fake bleibt. |
| `traceparent` aus eigenem Code statt OpenTelemetry-Bibliothek | Noch kein offizielles OpenTelemetry-SDK für Dart. Spans aus der App: [Murmli/BackOffice#7](https://github.com/Murmli/BackOffice/issues/7). |
| Sampled-Flag `01` | Support-Code führt immer zu einem aufgezeichneten Trace, ohne die API-Sonderregel für `00`. |
| Eigener Interceptor statt `talker_dio_logger` | Loggt (Stand 5.2.0) volle URL samt Query, standardmäßig Bodies, bei Fehlern Header, die Trace-ID nie in Antwort- und Fehler-Logs. |
| Opt-out ohne Einwilligungsdialog, Sitzungen an, Debug-Builds melden nie | [#96](https://github.com/Murmli/MurmliV2/issues/96): Abstürze kommen ohne Zutun an, Crash-free Rate braucht Sitzungen, Entwicklungsfehler gehören nicht in Sentry. |
| Ungesendete Berichte selbst löschen, vor und nach `Sentry.close()` | `sentry_flutter` (Stand 10.5.0) kann gecachte Berichte nicht verwerfen und sendete sie nach dem Wiedereinschalten. Vorher, weil die nativen SDKs beim Beenden bis zu 2 Sekunden senden (iOS alle gecachten), danach, weil sie währenddessen schreiben. Verzeichnisse in `getApplicationCacheDirectory()` laut sentry-java 8.64.0 (`sentry`) und sentry-cocoa 9.35.0 (`io.sentry`, `SentryCrash`). |
| Fehlerdialog global aus `apiClientProvider` statt pro Aufrufer | Jeder fehlgeschlagene Request bekommt ohne Zutun einen Support-Code. |
| `POST /v1/sync` direkt über die Dio-Instanz von `apiClientProvider`, nicht über ein Retrofit-Interface | Der Kern braucht die rohe Antwort: Problem Details nach `type`, `Retry-After`, das Halbieren nach 413, je Request die Ausnahme vom Fehlerdialog und die eigene Zeitgrenze von 60 s. Entschieden, noch nicht gebaut: Retrofit für die übrigen Endpunkte (eigenes Issue). |
| Trace-ID als Tag statt in Sentrys Trace-Kontext | Tags sind durchsuchbar, der Trace-Kontext gehört Sentrys Propagation. |
| Kein `sentry_dio` | Meldet fehlgeschlagene Requests selbst, setzt Trace-Header (`sentry-trace`, `baggage`), schreibt Breadcrumbs mit voller URL. |
| `print`- und HTTP-Breadcrumbs aus, Screenshots und View Hierarchy beim Standard (aus) | `print`-Breadcrumbs enthielten Talkers Request-Logs von der Konsole, HTTP-Breadcrumbs die volle URL. |
| `local-data` schon jetzt aus den Sicherungen des Systems | Die Daten gehören zum angemeldeten Konto, eine Wiederherstellung auf einem anderen Gerät oder nach dem Abmelden brächte fremde oder veraltete Daten zurück. Mit dem Abgleich kommen sie ohnehin vom Server. |
| Downgrade der lokalen Datenbank legt alle Tabellen neu an | Ein Downgrade kommt nur beim Wechsel auf einen älteren Build vor, eine Rückwärts-Migration je Version wäre Aufwand ohne Nutzen. Die abgeglichenen Daten holt der nächste Abgleich vom Server, verloren gehen nur noch nicht gesendete Kommandos. Auch der älteren Version unbekannte Tabellen fallen weg, sonst scheiterte ein späteres Upgrade, das sie wieder anlegt. |
| Sprache und Fehlerberichte je Konto abgeglichen, die Darstellung (System, Hell, Dunkel) je Gerät | Entscheidung des Nutzers ([#195](https://github.com/Murmli/MurmliV2/issues/195)): Sprache und die Entscheidung über Fehlerberichte trifft man einmal für alle Geräte, die Darstellung hängt vom Gerät ab. |
| Lokale Kategorie-Reihenfolgen beim Upgrade auf Version 4 verworfen statt übernommen | Die App war noch nicht live. Ein Übernehmen bräuchte ein Kommando mit der ID des persönlichen Bereichs, die erst der Abgleich kennt, und überschriebe die Reihenfolge anderer Geräte. |
| Modelle nur mit dart_mappable, nicht freezed | Ein Generator für Gleichheit, `copyWith` und Serialisierung. Verworfen (2026-11-27): freezed daneben. |
| Nachfragen nur über `showConfirmationDialog` bzw. `showSlideToConfirmDialog` mit gemeinsamem Rahmen (`ConfirmationDialogFrame`) statt `AlertDialog` mit `TextButton`s | Ein Stil aus dem Design für alle Nachfragen: Icon-Kachel, Titel, Text, darunter Bestätigung und „Abbrechen“ in voller Breite. `isDestructive` (beim Schieberegler immer) färbt Kachel und Bestätigung rot. |
| Strukturprüfungen als Tests in `flutter test` statt als Analyzer-Plugin, `custom_lint` oder `package:analyzer` | Keine neue Abhängigkeit und kein CI-Schritt: `analyzer` und `path` sind nur transitiv vorhanden, ein direkter Eintrag änderte `pubspec.yaml` und die Lockfile. Für Direktiven und Token reicht ein regulärer Ausdruck über den geschwärzten Quelltext. Verworfen: Analyzer-Plugin, `custom_lint`, `package:analyzer`. |
| Riverpod in Features nur unter `widgets/` und `providers/`, Seiten ohne `ref` | Auf Seiten mit `ref` wuchsen die Dateien früher dick. Verworfen: Seiten mit `ref` und Dateinamen-Suffixe wie `_shell` oder `_controller` (kollidieren mit `_provider.dart` und erzwingen Benennung statt Struktur). Bekannte Lücke: Ein darstellendes Widget mit `ref` in `widgets/` stoppen nur die Zeilengrenze und das Review. |
| `dialogTheme.titleTextStyle` bleibt ungesetzt | Das schlichte `AlertDialog` von `showMessageDialog` verlöre sonst seinen größeren Titel (`headlineSmall`); den Titelstil des Baukastens setzt nur der gemeinsame Rahmen (`ConfirmationDialogFrame`). Entschieden, noch nicht gebaut: `showMessageDialog` auf dem gemeinsamen Rahmen; entfällt dann samt Eintrag im Theme. |
| SnackBar und Aufklappmenü ohne Eintrag im Theme | Weder das Board noch die alte Liste haben dafür einen eigenen Stil, Material-Standard bis [#212](https://github.com/Murmli/MurmliV2/issues/212). |
| Keine Golden-Tests im Repository | Das Aussehen prüft ein Mensch, Pixelbilder hängen von Schriften und Rendering der Plattform ab. |
