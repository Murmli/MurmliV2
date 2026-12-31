# Apple

Signieren der iOS-App und Auslieferung über TestFlight. Flavors und Bundle-IDs in [app.md](app.md#flavors), Sentry-Upload in [ci.md](ci.md#app).

## Einrichtung bei Apple

- Team Murmli im Apple Developer Program.
- App ID `de.murmli.app.dev` mit den Capabilities „Sign In with Apple“ als eigene primäre App ID und „Associated Domains“ für die [Einladungslinks](app.md#links-öffnen-die-app).
- Services ID `de.murmli.admin.dev` für die [Anmeldung im Browser](authentication.md#anmeldung-im-browser) (nur ein Mensch): mit „Sign In with Apple“, verknüpft mit der App ID `de.murmli.app.dev`, Domain `admin.dev.murmli.de`, Return URL `https://admin.dev.murmli.de/`. Apple verlangt die Return URL auch bei der Anmeldung im Popup, sie muss genau der gleichen, die der Admin-Bereich sendet. Eine falsche Services ID oder Return URL wirkt dort wie ein Abbruch, den Fehler zeigt nur das Popup von Apple ([authentication.md](authentication.md#anmeldeseite)). Sie braucht weder Schlüssel noch Client Secret: `auth` prüft für den Browser nur das ID-Token.
- [Schlüssel für Sign in with Apple](#schlüssel-für-sign-in-with-apple) an der App ID `de.murmli.app.dev` (nur ein Mensch), mit dem `auth` nach dem Löschen eines Kontos die Verbindung im Apple Account trennt ([authentication.md](authentication.md#token-von-apple)).
- Adresse für die Benachrichtigungen über [Änderungen am Apple Account](authentication.md#änderungen-am-apple-account) (nur ein Mensch, nach dem ersten Deploy mit dem Endpunkt): `https://id.dev.murmli.de/apple/notifications`, einzutragen an der App ID `de.murmli.app.dev` unter „Sign In with Apple“ > „Configure“. Apple nimmt sie nur an einer primären App ID an und nur eine je Gruppe, die verknüpfte Services ID braucht also keine eigene. Ohne sie benachrichtigt Apple `auth` nie.
- Ein Zertifikat „Apple Distribution“, gültig etwa ein Jahr ([erneuern](#zertifikat-erneuern)).
- Team-Schlüssel der App Store Connect API mit der Rolle Admin.
- App-Store-Profil „Murmli Dev App Store“ für `de.murmli.app.dev` (legt `sigh` an, wenn es fehlt).
- App Store Connect: App „Murmli Dev“ mit interner TestFlight-Gruppe mit automatischer Verteilung, jeder verarbeitete Build geht direkt an die Tester. TestFlight-Builds laufen nach 90 Tagen ab.
- `production`: [`production` bauen](#production-bauen).

## Build in der CI

- `prepare_signing` stellt nur auf dem Runner die Configuration `Release-<flavor>` auf manuelles Signieren mit Team und Profil um.
- `flutter build ipa` (Stand 3.50) erzeugt bei `CODE_SIGN_STYLE = Manual` die Export-Options selbst und findet das Profil per Namen in `~/Library/Developer/Xcode/UserData/Provisioning Profiles`, wo fastlane es für Xcode 16 und neuer ablegt.
- `flutter build ipa` endet auch erfolgreich, wenn nur der Export scheitert, deshalb prüft der Step, ob eine IPA entstand.
- Mit `deliver`: Symbole nach Sentry ([ci.md](ci.md#app)), IPA als Artifact `ios-ipa` für einen Tag.

## Upload nach TestFlight

`deliver-app.yml` lädt `ios-ipa` per `upload_to_testflight` hoch, ohne auf die Verarbeitung zu warten. Zeitpunkt und macOS: [Entscheidungen](#entscheidungen).

## Secrets

Repository-Secrets ([Entscheidungen](#entscheidungen)): `APPLE_CERTIFICATE_DATA` (.p12, Base64), `APPLE_CERTIFICATE_PASSPHRASE`, `APPLE_APP_STORE_CONNECT_KEY` (.p8, Base64), `APPLE_APP_STORE_CONNECT_KEY_ID`, `APPLE_APP_STORE_CONNECT_ISSUER_ID`, `APPLE_TEAM_ID`. Die Team-ID steht zusätzlich als `Apple:TeamId` in den appsettings des AppHost, für das Client Secret von `auth` ([authentication.md](authentication.md#konfiguration)) und für die AASA-Datei der Website ([website.md](website.md#deploy-und-werte)), dort ist sie ohnehin öffentlich.

Im Environment `development`: `SIGN_IN_WITH_APPLE_KEY` und `SIGN_IN_WITH_APPLE_KEY_ID` ([Schlüssel für Sign in with Apple](#schlüssel-für-sign-in-with-apple)).

## Build-Nummer

- Build-Nummer ist `github.run_number` (`CFBundleVersion`, auf Android `versionCode`), Pull Requests hinterlassen Lücken.
- TestFlight lehnt eine schon hochgeladene Build-Nummer ab, „Re-run all jobs“ nach einem erfolgreichen Upload scheitert deshalb.
- „Re-run failed jobs“ wiederholt Upload oder Deploy einzeln, den Upload mit der App des Laufs, solange das Artifact existiert (ein Tag). Danach baut „Re-run all jobs“ neu mit derselben Build-Nummer, und der Upload der anderen Plattform scheitert, falls er schon gelungen war.

## Abläufe

### Zertifikat erneuern

1. Neues Zertifikat „Apple Distribution“ anlegen, solange das alte gilt (höchstens drei pro Team).
2. Als .p12 exportieren, `APPLE_CERTIFICATE_DATA` (Base64) und `APPLE_CERTIFICATE_PASSPHRASE` ersetzen.
3. Profil „Murmli Dev App Store“ im Developer-Portal löschen, sonst scheitert `sigh` am vergebenen Namen (`fail_on_name_taken`).
4. Erst dann das alte Zertifikat widerrufen: Hochgeladene, nicht eingereichte Builds eines widerrufenen Zertifikats können zu „Invalid Binary“ werden.

### Schlüssel für Sign in with Apple

Ein Mensch mit der Rolle Account Holder oder Admin legt ihn an, vor dem ersten Deploy, der ihn braucht: Fehlt eines der beiden Secrets, bricht `deploy-backend.yml` ab. Er ist nicht der Schlüssel der App Store Connect API.

1. Im Developer-Portal unter „Keys“ einen Schlüssel mit „Sign in with Apple“ anlegen und ihm die primäre App ID `de.murmli.app.dev` zuordnen.
2. Die .p8-Datei herunterladen und im Passwortmanager ablegen, Apple gibt sie nur einmal heraus.
3. Beide Secrets setzen, im Ordner der Datei und mit ihrem Namen (der zweite Befehl fragt die Key-ID ab), sie wirken mit dem nächsten Deploy:

   ```zsh
   base64 -i AuthKey.p8 | tr -d '\n' | gh secret set SIGN_IN_WITH_APPLE_KEY --env development --repo Murmli/MurmliV2
   gh secret set SIGN_IN_WITH_APPLE_KEY_ID --env development --repo Murmli/MurmliV2
   ```

Erneuern, wenn er verloren oder in fremde Hände geraten ist: einen zweiten anlegen (Apple erlaubt zwei je primärer App ID), beide Secrets ersetzen, deployen und erst dann den alten im Portal widerrufen.

### Neue Vereinbarungen

Nach neuen oder geänderten Vereinbarungen scheitern Uploads und API-Aufrufe mit 403 „A required agreement is missing or has expired“, bis der Account Holder sie in App Store Connect unter „Business“ annimmt.

### Neue Capability

In dieser Reihenfolge, sonst scheitert das Signieren im Pull Request am alten Profil:

1. Capability an der App ID aktivieren, dann das Profil „Murmli Dev App Store“ per „Edit“ > „Generate“ neu erzeugen. Löschen geht auch (`sigh` legt es neu an), dann scheitert aber ein gleichzeitig laufender zweiter iOS-Job an `fail_on_name_taken`.
2. Im Pull Request das Entitlement in `src/app/ios/Runner/Runner.entitlements` ergänzen.

### `production` bauen

Noch nicht gebaut, die CI baut nur `development` (Abschnitt entfällt, sobald sie `production` baut). Es fehlen der Transfer der Live-App samt App-Eintrag und App ID `de.murmli.app` ins Team Murmli, danach an der App ID „Sign In with Apple“ als eigene primäre App ID, dort die Adresse für die Benachrichtigungen wie unter [Einrichtung bei Apple](#einrichtung-bei-apple), aber mit dem Host von `auth` in `production`, „Associated Domains“ und ein eigener [Schlüssel für Sign in with Apple](#schlüssel-für-sign-in-with-apple) (alles ein Mensch), ein Eintrag für `production` in der Signing-Map von `prepare_signing` und der echte Host der Einladungslinks: `INVITATION_LINK_HOST` in den Configurations ohne Flavor und für `production` sowie auf Android `invitationLinkHost` in `build.gradle.kts` stehen auf dem Platzhalter `invitation-links.invalid`. Die Live-App nutzt Sign in with Apple nicht, Nutzer müssen nicht migriert werden.

### fastlane aktualisieren

Im Repo-Root:

```bash
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD/src/app:/work" -w /work "ruby:$(cat src/app/.ruby-version)-slim" bundle lock --add-platform arm64-darwin --update fastlane
```

Nach einer Änderung am `Gemfile` ohne `--update fastlane`.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Signieren per fastlane (`prepare_signing`), Bauen per `flutter build ipa` | Verworfen: `flutter build ios --config-only` plus `build_app`/gym (BoundfoxStudios/Flugwacht). Flavor, Build-Nummer und `--split-debug-info` müssten über `Generated.xcconfig` hinein, das Archiv läge außerhalb der Suchpfade von `sentry_dart_plugin` (Stand 3.7.0). |
| Manuelles Signieren | Automatisches legt auf jedem neuen Runner ein Entwicklungszertifikat an, bis das Kontingent des Teams erschöpft ist (in Flugwacht passiert). |
| Kein `DEVELOPMENT_TEAM` im Xcode-Projekt | Die CI setzt das Team pro Lauf, der Simulator braucht keins. |
| Kein fastlane match | Bräuchte Repo oder Bucket für Zertifikate und Profile plus `MATCH_PASSWORD`. |
| Signieren auch in Pull Requests | Abgelaufenes Zertifikat, Profil ohne neue Capability oder fehlende Vereinbarung fallen vor dem Merge auf. |
| Apple-Secrets zum Signieren und Hochladen im Repository, nicht im Environment `development` | Pull Requests signieren, das Environment lässt nur `main` zu. Pull Requests aus Forks scheitern ohne Secrets, hingenommen: Nur Maintainer öffnen welche. Den Schlüssel für Sign in with Apple braucht nur der Deploy, er liegt deshalb im Environment. |
| Upload in `deliver-app.yml` nach allen Checks, unabhängig von `deploy-backend` (Android ebenso) | In `build-app` (parallel zu `lint`, `test`, `vulnerability-scan`) kämen auch Builds mit roten Checks in den Test. Upload und Deploy blockieren sich nicht gegenseitig. |
| Upload auf macOS | `upload_to_testflight` nutzt altool, das es nur auf macOS gibt. Unter Linux (Stand fastlane 2.242.0) bräuchte es Apples Transporter für Linux, den die Runner nicht haben, und eine `AppStoreInfo.plist`, die `flutter build ipa` nicht erzeugt. |
| IPA als Artifact im öffentlichen Repo | Hingenommen: nur für den App Store signiert (Profil ohne Geräte), ohne Secrets und Dart-Symbole, der Rest (auch die Team-ID im eingebetteten Profil) ist ohnehin öffentlich, verfällt nach einem Tag. |
| `ITSAppUsesNonExemptEncryption` auf `false` (`Info.plist`) | Nur HTTPS, das ist von der Exportkontrolle ausgenommen. Ohne den Eintrag wartet jeder Build auf „Missing Compliance“. |
| API-Schlüssel mit der Rolle Admin | `sigh` legt Profile an, dokumentiert ist das nur für Admin, nicht für App Manager. |
