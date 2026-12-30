# Authentifizierung

Better Auth läuft als Node-Dienst `auth` (`src/auth`), stellt kurzlebige JWTs aus, die API prüft sie lokal.

## Anmeldung

So melden sich die App und andere Clients ohne Browser an, für den Admin-Bereich gilt [Anmeldung im Browser](#anmeldung-im-browser).

1. `POST /api/auth/sign-in/email` (E-Mail, Passwort) oder `POST /api/auth/sign-in/social` (ID-Token von [Apple bzw. Google](#apple-und-google)). Signiert ist das Session-Token nur im Header `set-auth-token` (Plugin `bearer`, `requireSignature: true`), nicht im Body.
2. `GET /api/auth/token` mit `Authorization: Bearer <Session-Token>` liefert das JWT: ES256, 15 Minuten gültig, nur `sub` (Better-Auth-ID), `iss` (`BETTER_AUTH_URL`), `aud` (`murmli-api`), `iat`, `exp` und allein bei Personen aus der [Liste der Umgebung](#liste-der-umgebung) `initial_admin: true`.
3. API-Aufrufe mit `Authorization: Bearer <JWT>`, vor Ablauf neues JWT per Schritt 2. Den Live-Kanal prüft die API nur beim Verbinden, eine offene Verbindung überdauert das Ablaufen ihres JWT; ihre Höchstdauer (Standard 20 bis 25 Minuten) begrenzt das, danach verbindet sich das Gerät mit einem frischen JWT neu ([sync.md](sync.md#dauer-und-herunterfahren)). Mit dem Beginn der Löschung des Kontos endet sie ([Konto löschen](#konto-löschen)).
4. `POST /api/auth/sign-out`, sonst gilt die Session 30 Tage ohne Nutzung (`session.expiresIn`). Jeder Abruf eines JWT (`GET /api/auth/token`) mehr als einen Tag nach der letzten Verlängerung (`updateAge`) verlängert sie.

Was die App anbietet: [app.md](app.md#anmeldung).

## Anmeldung im Browser

Aus dem Browser meldet sich nur der [Admin-Bereich](admin.md) an, mit denselben Konten wie die App. Wie die Seite das JWT hält und erneuert: [admin.md](admin.md#anmeldung-und-session).

- Die Session liegt nur in einem Cookie, das Skripte nicht lesen können: `better-auth.session_token` mit `HttpOnly`, `SameSite=Lax` und `Path=/`, ohne `Domain` und damit nur für `auth`, bei einer Adresse mit https zusätzlich mit `Secure` und dem Präfix `__Host-`. Es übersteht das Schließen des Browsers und gilt wie die Session der App 30 Tage ohne Nutzung; verlängert ein Abruf des JWT die Session, kommt mit der Antwort auch das Cookie neu. Skripte bekommen nur das JWT und rufen damit die API auf wie die App.
- `auth` entscheidet vor allem anderen nach dem Header `Origin` (`src/auth/src/server.ts`):

  | `Origin` | Antwort |
  | --- | --- |
  | fremd, auch `null` | 403 ohne Freigabe für den Browser, auch auf den Preflight |
  | keiner | wie für die App. Ein mitgeschicktes Cookie verwirft `auth` vorher: Browser senden es auch beim direkten Öffnen einer Adresse, dann ohne `Origin`, und `/api/auth/get-session` zeigte so die Session an. |
  | Adresse des Admin-Bereichs (`ADMIN_ORIGIN`) | von Better Auth nur die Allowlist in `src/auth/src/authentication/admin.ts`, sonst 404 |

- Die Allowlist enthält `POST /api/auth/sign-in/social`, `GET /api/auth/token` und `POST /api/auth/sign-out`. `POST /api/auth/sign-in/email` kommt nur dazu, wo `auth` den [Test-Nutzer](#nutzer-anlegen) anlegt (`SEED_USER_EMAIL`), also lokal und in Tests: Apple erlaubt keine Anmeldung auf `localhost`. In Azure antwortet der Endpunkt dem Admin-Bereich mit 404.
- `admin.ts` reicht keine Antwort von Better Auth durch, sondern baut jede neu: Status, Cookies und Freigabe für den Browser (mit Credentials, sonst käme das Cookie nicht mit), einen Body nur bei `GET /api/auth/token` und darin nur das JWT. Better Auth nennt die Session an vielen Stellen, in Bodys (etwa der Anmeldung, `get-session` und `list-sessions`) und im Header `set-auth-token`, den es für Skripte freigibt und an jede Antwort hängt, die das Cookie setzt, auch an `GET /api/auth/token`, wenn der Abruf die Session verlängert. Fehler der Datenbank verschweigt Better Auth (`POST /api/auth/sign-out` antwortet dann 200, `GET /api/auth/token` 401), deshalb antwortet `admin.ts` auf beiden Wegen stattdessen mit 500 und ohne Cookie, wenn die Session danach noch besteht oder die Datenbank scheitert.
- Vor fremden Seiten schützt nur der genaue Vergleich des `Origin`, nicht `SameSite`: Alle Adressen unter `murmli.de` gelten als eine Site, auch die Website und andere Umgebungen. Better Auth prüft ihn selbst nur, wenn eine Anfrage außer `GET` ein Cookie trägt, etwa beim Abmelden, und bei `POST /api/auth/sign-in/email` auch ohne Cookie; dafür steht `ADMIN_ORIGIN` in `trustedOrigins`.
- Die API gibt per CORS dieselbe eine Adresse frei (`Admin:Origin`, `AddApi()`), mit allen Methoden und Headern, aber ohne Credentials: Sie nutzt keine Cookies, das JWT steht im Header `Authorization`. Anfragen mit fremdem `Origin` lehnt sie nicht ab, der Browser gibt deren Antwort nur nicht an die Seite weiter. Das genügt, denn eine fremde Seite hat kein JWT. Zur Reihenfolge in der Pipeline: [api.md](api.md#pipeline).
- Den Weg der App berührt das nicht: Sie sendet weder `Origin` noch Cookies, ihre Anfragen und die Antworten darauf gehen unverändert durch Better Auth.

### Anmeldeseite

- Apple und Google liefern das ID-Token direkt an die Seite, über ein Popup und ein Skript des Anbieters (Sign in with Apple JS, Google Identity Services). Die Seite schickt es per `POST /api/auth/sign-in/social` an `auth`, ohne Nonce, und holt danach ein JWT. Kommt dabei 401, hat der Browser das Cookie nicht behalten, das zeigt sie als gescheiterte Anmeldung.
- Apple: Services ID aus `Apple:ServicesId`, Return URL ist die Adresse des Admin-Bereichs mit `/` am Ende (in Dev `https://admin.dev.murmli.de/`). Aufgerufen wird sie im Popup-Ablauf nie, den Authorization Code verwirft die Seite. Lokal steht an dieser Stelle das Formular für den [Test-Nutzer](#nutzer-anlegen).
- Google: Client-ID aus `Google:WebClientId`, den Button zeichnet Google selbst.
- Ein Abbruch zeigt nichts, alles andere von Apple und jede Ablehnung durch `auth` eine Fehlermeldung. Google meldet der Seite weder einen Abbruch noch ein blockiertes Popup, sie kann beides nicht anzeigen. Lädt das Skript eines Anbieters nicht, lässt es sich auf der Seite erneut laden.
- Stimmt bei Apple die Services ID oder die Return URL nicht, wirkt die Anmeldung wie ein Abbruch: Den Fehler zeigt nur Apples Popup, die Seite erfährt nach dem Schließen nur `popup_closed_by_user` und bleibt still. Dann zuerst die [Einrichtung bei Apple](apple.md#einrichtung-bei-apple) prüfen.
- Fehlt bei Google die Adresse am Web-Client ([Sign in with Google](#sign-in-with-google)), bleibt an der Stelle des Buttons der Platzhalter stehen, den Google zuerst zeichnet. Den Grund nennen nur die Konsole („The given origin is not allowed for the given client ID.“) und nach einem Klick eine Fehlerseite von Google. Änderungen dort wirken erst nach 5 Minuten bis einigen Stunden.

### Prüfung in Dev

Offen, bis ein Mensch es in Dev geprüft hat, dann entfällt der Abschnitt: in Safari anmelden, den Admin-Bereich länger als 7 Tage nicht öffnen (ein Besuch nach mehr als einem Tag setzt das Cookie neu), dann aufrufen. Man ist noch angemeldet. WebKit kann ein Cookie auf 7 Tage begrenzen, wenn dessen Host per CNAME auf eine andere Domain zeigt als die Seite, und `id.dev.murmli.de` und `admin.dev.murmli.de` zeigen auf verschiedene Container Apps. Tut es das, gehört die Grenze oben zum Cookie.

## Apple und Google

- Better Auth prüft Signatur, Issuer, Audience (Apple: `Apple:BundleIdentifier` für die App oder `Apple:ServicesId` für den Browser, Google: `Google:WebClientId` für beide, in der App `serverClientId`, alle kein Geheimnis) und Alter (höchstens 1 Stunde) des ID-Tokens.
- Dasselbe Anbieterkonto führt in App und Browser zu demselben Nutzer: Better Auth sucht nach Anbieter und `sub`, und `sub` ist bei Apple für alle Apps und Services IDs eines Teams gleich, bei Google je Google-Konto.
- Einen `nonce` im Token prüft Better Auth nur, wenn auch die Anfrage an `auth` einen nennt: Bei Apple muss er dem rohen Nonce daraus oder dessen SHA-256 (hex) gleichen, bei Google dem rohen. Better Auth vergibt keine Nonces, Tokens bleiben trotz Nonce bis zum Höchstalter wiederverwendbar.
- Die erste Anmeldung legt den Nutzer mit leerem Namen an (`disableSignUp` gilt nur für E-Mail).
- Better Auth verlangt eine E-Mail pro Nutzer (sonst 401), `mapProfileToUser` setzt immer `<sub>@apple.placeholder.invalid` bzw. `<sub>@google.placeholder.invalid` (nie zugestellt, pro Anbieterkonto eindeutig, daher nie implizit mit anderen Nutzern verknüpft), bei Google auch leeren Namen, kein Bild, `emailVerified` false.
- Better Auth speichert weder ID-Token (`databaseHooks` für `account` setzen es auf `NULL`) noch Refresh-Token und widerruft nie beim Anbieter (Apple: [#51](https://github.com/Murmli/MurmliV2/issues/51)).

### Sign in with Google

- Einrichtung (nur ein Mensch): Google-Cloud-Projekt „Murmli Dev“, getrennt von [„Murmli Google Play“](google-play.md#einrichtung-bei-google-play), mit Google Auth Platform, Zielgruppe „Extern“, Status „Testing“ (Anmeldung mit Basisdaten braucht keine Testnutzer), Web-Client (`Google:WebClientId`) und je einem Android-Client für `de.murmli.app.dev` pro SHA-1 aller App-Signaturschlüssel von Google Play samt „Previous app signing keys“ (Play signiert ältere Android-Versionen wie 13 weiter damit) und des Upload-Schlüssels. Debug-Schlüssel bekommen keinen, Debug-Builds melden sich daher nicht mit Google an.
- Fehlt ein SHA-1, wirkt die Anmeldung wie ein Abbruch (`UNREGISTERED_ON_API_CONSOLE` im `adb logcat` der Play-Dienste). SHA-1 der installierten App: APK per `adb shell pm path de.murmli.app.dev` und `adb pull` holen, dann `apksigner verify --print-certs` (Android Build-Tools), nicht `keytool -printcert -jarfile` (Play-APKs ohne v1-Signatur).
- Einrichtung für den Browser (nur ein Mensch), ohne Redirect-URI: zuerst `murmli.de` als autorisierte Domain des Projekts, dann am selben Web-Client als autorisierte JavaScript-Quellen `https://admin.dev.murmli.de` und für lokal `http://localhost` und `http://localhost:5022` (Google verlangt beide). Apple: [apple.md](apple.md#einrichtung-bei-apple).
- Entschieden, noch nicht eingerichtet: eigenes Google-Cloud-Projekt für Produktion (Googles OAuth-Richtlinien verlangen Trennung von Test und Produktion), entfällt, sobald es hier steht.

## Konfiguration

- Lokal lauscht `auth` fest auf Port 5021 (stabile Adresse etwa für Flavor [`local`](app.md#flavors)), in Azure 0 bis 1 Replica.
- `better-auth-secret` (`BETTER_AUTH_SECRET`) verschlüsselt die privaten Schlüssel in `jwks` und signiert Session-Tokens, ein neuer Wert macht Schlüssel unlesbar und Sessions ungültig. Rotation über `BETTER_AUTH_SECRETS` braucht eine AppHost-Änderung.
- `auth-service-key` (`AUTH_SERVICE_KEY`) ist der einzige Schutz der Endpunkte `POST /service/delete-user` und `POST /service/apple-notification` am öffentlichen Ingress, jederzeit ersetzbar (wirkt ab dem nächsten Deploy).
- `initial-admins` (`INITIAL_ADMINS`) ist die [Liste der Umgebung](#liste-der-umgebung) mit Personen, deren Konto beim Anlegen die Rolle `admin` bekommt: Einträge `apple:<ID>` oder `google:<ID>`, durch Komma getrennt, etwa `apple:000001.invented.0001,google:100000000000000000001` (erfunden). Leerzeichen um einen Eintrag zählen nicht. Die Liste ist optional: Fehlt der Wert, ist er leer oder `none`, gibt es keine. Mit einem unlesbaren Wert startet `auth` nicht (`src/auth/src/authentication/initial-admins.ts`): ein leerer Eintrag, ein anderer Anbieter oder eine ID mit anderen Zeichen als `A` bis `Z`, `a` bis `z`, Ziffern, `.`, `_` und `-`. Die Meldung nennt nur die Variable, das Format und die Nummer des Eintrags, nie den Inhalt.
- `ADMIN_ORIGIN` (`auth`) und `Admin:Origin` (API) sind die Adresse des Admin-Bereichs, die einzige, von der beide [Browser zulassen](#anmeldung-im-browser). Beide setzt `AddAdmin` im AppHost aus `GetPublicUrl()` von `admin`: lokal `http://localhost:5022` (nicht `127.0.0.1`), in Dev `https://admin.dev.murmli.de`. Fehlt sie, startet weder `auth` noch die API.
- `Apple:ServicesId` (`APPLE_SERVICES_ID`) steht wie `Apple:BundleIdentifier` je Umgebung in den appsettings des AppHost, fehlt sie, startet er nicht.
- `RequireHttpsMetadata=false` bekommt die API nur im Run-Mode, `auth` spricht lokal nur http.

## Dienst `auth`

- Node führt TypeScript ohne Build per Type Stripping aus (`node src/main.ts`): nur Syntax, die ohne Typen läuft (`erasableSyntaxOnly`), Importe mit `.ts`.
- Node-Version nur in `src/auth/.nvmrc`, daraus erzeugt Aspire beim Publish das Dockerfile.
- In Azure meldet sich `auth` per Entra-Token als `backend-identity` bei Postgres an (`PGUSER`, nur im Publish-Mode).
- Vor dem Lauschen [migriert](database.md#schemas) `auth` sein Schema und legt den [Test-Nutzer](#nutzer-anlegen) an, scheitert das, endet es mit Fehler.

### Rate Limiting

- Nur in Azure (`NODE_ENV=production`), im Speicher pro Replica, Client-IP aus `X-Forwarded-For`.
- Offen, bis ein Mensch nach dem ersten Deploy prüft, ob Container Apps an ein vom Client gesendetes `X-Forwarded-For` anhängt (dann entfällt der Punkt): normal und mit gefälschtem Header anmelden, beide Sessions müssen die echte IP tragen, kein Log „Rate limiting could not determine a client IP“. Falls ja, `advanced.ipAddress.trustedProxies` setzen.

## Nutzer anlegen

- Lokal (Run-Mode): `auth` legt beim Start `test@murmli.de` mit Passwort `password` und der festen Better-Auth-ID `local-test-user` an, falls er fehlt (Postgres ohne Volume). Sein Konto bekommt den [Zugang zum Admin-Bereich](#zugang-zum-admin-bereich) von selbst, sobald `GET /v1/users/me` es anlegt, denn die lokale Datenbank beginnt bei jedem Start leer. Die API erkennt ihn an der ID, das JWT trägt keine E-Mail. Jedes andere lokale Konto bleibt ohne Zugang, wenn es die [Liste der Umgebung](#liste-der-umgebung) nicht nennt.
- Außerhalb der lokalen Umgebung gibt es diesen Weg zum Zugang nicht, das ist dreifach gesichert:
  1. Der AppHost übergibt die ID nur im Run-Mode, an `auth` als `SEED_USER_ID` und an die API als `Admin:LocalTestUserId`.
  2. Ist `Admin:LocalTestUserId` in einem anderen Environment als `Development` gesetzt, startet die API nicht (`AdminOptionsValidator`). Dev läuft als `Production` ([api.md](api.md#entscheidungen)).
  3. Jede andere ID vergibt Better Auth zufällig, auch bei `npm run create-user`, keine lautet also `local-test-user`.
- Azure (nur ein Mensch): `az containerapp exec --name auth --resource-group rg-murmli-dev --command sh`, darin `npm run create-user -- <email> <name>` (fragt das Passwort ab).

## Datenmodell

- `identity.users` trägt nur zufällige eigene Id, `auth_user_id` (gleich `sub`, unique), Anlagezeitpunkt, den Beginn der Löschung (`deletion_started_at`, die Markierung „wird gelöscht“, [Konto löschen](#konto-löschen)), den UTC-Tag der letzten Anfrage (`last_request_on`), den Anzeigenamen (`display_name` und drei Spalten dazu, siehe unten) und die Rollen (`roles`, Standard leer), derzeit nur `admin` für den [Zugang zum Admin-Bereich](#zugang-zum-admin-bereich); E-Mail kennt nur Better Auth. Nutzerdaten hängen an der eigenen Id, ein Providerwechsel berührt so nur die Zuordnung.
- `last_request_on` setzt die Kontoanlage, danach schreibt ihn `UserTelemetryMiddleware` höchstens einmal am Tag: nur wenn der gelesene Tag fehlt oder vor dem heutigen UTC-Tag der Serveruhr liegt, mit derselben Bedingung im `UPDATE`, so schreibt von gleichzeitigen ersten Anfragen eines Tages nur eine. Jede angemeldete Anfrage mit Konto zählt, auch während der Löschung.
- Den Anzeigenamen, unter dem Mitglieder geteilter Bereiche ein Konto sehen ([sync.md](sync.md#bereiche-und-mitglieder)), hält die API in `display_name`; von `auth`, Apple und Google übernimmt sie keinen (`mapProfileToUser` bleibt unverändert). Die Kontoanlage vergibt einen zufälligen, unbestätigten Namen (`DisplayNames.CreateRandom`): `Murmli`, ein Leerzeichen und eine Zahl von 1000 bis 9999. Ein Konto ohne Namen (angelegt vor dem Anzeigenamen oder von einer überlappenden alten Revision) bekommt bei seiner nächsten Anfrage einen von `UserTelemetryMiddleware`, außer es ist als „wird gelöscht“ markiert: `UserRegistry.AssignDisplayNameAsync` ruft `SyncAccountLifecycle.EnsureDisplayNameAsync` mit einem Zufallsnamen auf, das ihn nur setzt, solange keiner gesetzt ist (von gleichzeitigen Anfragen schreibt so nur eine), in derselben Transaktion das Profil für die Geräte des Kontos schreibt, sofern sein persönlicher Bereich schon besteht ([sync.md](sync.md#anzeigename-des-kontos)), und den Namen danach in die aktiven Mitgliedseinträge des Kontos übernimmt ([sync.md](sync.md#bereiche-und-mitglieder)). Scheitert das an einer Störung der Datenbank, antwortet die Middleware mit 503, sonst mit 500 ([api.md](api.md#pipeline)); ohne gesetzten Namen versucht es die nächste Anfrage erneut. Bestätigt ist ein Name, sobald `display_name_confirmed_at` gesetzt ist, `display_name_changed_on` und `display_name_change_count` zählen Umbenennungen je UTC-Tag. Setzen und bestätigen kann ihn der Nutzer per `PUT /v1/users/me/display-name` ([api.md](api.md#anzeigename)) über `SyncAccountLifecycle.ChangeDisplayNameAsync`: unter der Sperre des persönlichen Bereichs, ein anderer Name höchstens `Sync:MaxDisplayNameChangesPerDay` Mal (Standard 5) je UTC-Tag des `TimeProvider`, ein unveränderter nur bestätigt, ohne zu zählen; danach übernimmt es den Namen wie die Vergabe in Profil und aktive Mitgliedseinträge. Scheitert die Übernahme in einen Mitgliedseintrag an einer Störung, holt sie ein erneutes Setzen oder Bestätigen oder spätestens der nächste Aufräum-Lauf nach ([sync.md](sync.md#aufbewahrung-und-aufräumen)).
- `GET /v1/users/me` liefert `id`, `displayName` und `displayNameConfirmed` des Kontos und legt es beim ersten Aufruf an, in derselben Transaktion mit seinem Startguthaben ([billing.md](billing.md#startguthaben)), außer ein Löschvermerk (`identity.deleted_users`) verhindert es (dann 401). Für ein markiertes Konto schließt er die Löschung ab und antwortet mit 401, auch wenn RevenueCat oder `auth` dabei scheitert, bei einer Störung der Datenbank mit 503; ein Konto legt er dabei nie an ([Konto löschen](#konto-löschen)).
- Den persönlichen Bereich des Abgleichs und mit ihm die erste Einkaufsliste legt der Server beim ersten Abgleich des Kontos an oder, wenn der Nutzer vorher seinen Anzeigenamen setzt oder bestätigt, bei `PUT /v1/users/me/display-name` ([sync.md](sync.md#anzeigename-des-kontos)) oder, wenn er vorher einem Bereich beitritt, bei `POST /v1/invitations/join` oder `POST /v1/scopes/{scopeId}/shared-subscription-offer/accept` ([sync.md](sync.md#beitritt)), nicht mit dem Konto; Geräte erfahren beides nur über den Abgleich ([sync.md](sync.md#erster-abgleich-eines-kontos)). `POST /v1/sync` legt nie ein Konto an, ohne Konto und ab der Markierung „wird gelöscht“ antwortet er mit 410 `account-gone`.

### Zugang zum Admin-Bereich

Anmelden kann sich im [Admin-Bereich](admin.md) jedes Konto, Zugang hat nur eines mit der Rolle `admin` in `identity.users.roles` ([#324](https://github.com/Murmli/MurmliV2/issues/324)). Wer sie hat, darf dort alles, an den Rechten in der App ändert sie nichts. Der Zugang endet mit dem Beginn der Löschung des Kontos, und die Rolle verschwindet mit der Zeile. Wie die API ihn prüft: [api.md](api.md#admin-bereich).

Die Rolle vergibt und entzieht nur ein Mensch, Agents nie: bestehenden Konten in der Datenbank, neuen vorab über die [Liste der Umgebung](#liste-der-umgebung). Kein Endpunkt der API und keine Seite kann sie ändern. Von Anfang an haben sie nur die Konten von Personen aus der Liste und das des lokalen [Test-Nutzers](#nutzer-anlegen). Einen Namen, den es nicht gibt, lehnt die Datenbank ab (`ck_users_roles`).

1. Konto-ID ermitteln (`identity.users.id`, nicht die Better-Auth-ID in `auth_user_id`): Zum Freischalten meldet sich die Person einmal im Admin-Bereich an und schickt die ID, die ihr die Seite „Kein Zugang“ zeigt. Dabei festhalten, wem sie gehört, nie in diesem öffentlichen Repo: Zum Entziehen ist das die einzige Zuordnung, denn die Abfrage unten nennt nur Konto-ID und den meist zufälligen Anzeigenamen.
2. In der Datenbank `murmli` der Umgebung freischalten:

   ```sql
   UPDATE identity.users SET roles = '{admin}' WHERE id = '<Konto-ID>';
   ```

   oder entziehen:

   ```sql
   UPDATE identity.users SET roles = '{}' WHERE id = '<Konto-ID>';
   ```

3. Prüfen, dass genau eine Zeile betroffen ist (`UPDATE 1`). Bei `UPDATE 0` gibt es kein Konto mit dieser ID, etwa weil es inzwischen gelöscht ist: Eine neue Anmeldung legt dann ein neues Konto mit neuer ID an, mit Zugang nur, wenn die [Liste der Umgebung](#liste-der-umgebung) die Person nennt.

Beides wirkt mit der nächsten Anfrage, ohne neue Anmeldung. Wer Zugang hat, zeigt:

```sql
SELECT id, display_name FROM identity.users WHERE 'admin' = ANY (roles);
```

#### Liste der Umgebung

`INITIAL_ADMINS` ([Konfiguration](#konfiguration)) nennt Personen, deren Konto die Rolle schon beim Anlegen bekommt ([#385](https://github.com/Murmli/MurmliV2/issues/385)), über die App wie über den Admin-Bereich. So muss in Dev niemand sie nach jedem Löschen der Datenbank neu eintragen: Die ID einer Person bei Apple oder Google bleibt dabei gleich, Konto-ID und Better-Auth-ID nicht.

- `auth` vergleicht die Liste bei jedem JWT mit den Anbieterkonten der Person (`"better-auth".account`) und nimmt bei einem Treffer `initial_admin: true` auf, nie die ID. Scheitert die Abfrage, gibt es kein JWT, sondern 500: Ohne die Angabe entstünde das Konto auf Dauer ohne Rolle. Ohne Liste fragt `auth` nichts ab.
- Die API beachtet die Angabe nur, wenn `GET /v1/users/me` ein Konto anlegt. Einem bestehenden Konto gibt sie die Rolle nicht, und eine entzogene kommt durch sie nicht zurück. Eine Berechtigung ist sie nicht: Den Zugang gibt allein `identity.users.roles`.
- Wer sich mit Apple und mit Google anmeldet, hat zwei Konten und braucht zwei Einträge. Konten mit Passwort kann die Liste nicht nennen.
- Wer die Rolle per SQL entzieht, nimmt auch den Eintrag aus dem Secret und deployt: Ein neues Konto der Person, etwa nach dem Löschen ihres Kontos oder der Datenbank, hätte die Rolle sonst wieder. Bis zum Deploy kann sie sich den Zugang so selbst zurückholen, mit einem vorher geholten JWT noch rund 20 Minuten länger. Deshalb danach noch einmal wie oben ausgeben, wer Zugang hat.
- Die Liste steht in Dev nur im GitHub-Secret `INITIAL_ADMINS` ([azure.md](azure.md#secret-parameter)), lokal, wenn gewünscht, im User-Secret `Parameters:initial-admins` des AppHost. Sie und die IDs darin gehören nie in dieses öffentliche Repo, auch nicht in Issues oder Pull Requests.

Sich oder eine andere Person eintragen:

1. Einmal anmelden und die Rolle wie oben per SQL vergeben, denn das bestehende Konto ändert die Liste nicht mehr.
2. In der Datenbank `murmli` der Umgebung den fertigen Wert für alle ausgeben, die die Rolle jetzt haben:

   ```sql
   SELECT string_agg(account."providerId" || ':' || account."accountId", ',')
   FROM "better-auth".account
   JOIN identity.users ON users.auth_user_id = account."userId"
   WHERE 'admin' = ANY (users.roles) AND account."providerId" IN ('apple', 'google');
   ```

   Wer in der Liste stand, sich seit dem letzten Löschen der Datenbank aber nicht angemeldet hat, fehlt darin. Einen einzelnen Eintrag liefert die Konto-ID:

   ```sql
   SELECT account."providerId" || ':' || account."accountId"
   FROM "better-auth".account
   JOIN identity.users ON users.auth_user_id = account."userId"
   WHERE users.id = '<Konto-ID>' AND account."providerId" IN ('apple', 'google');
   ```

3. Den Wert als Secret setzen (der Befehl fragt ihn ab), er wirkt ab dem nächsten Deploy:

   ```zsh
   gh secret set INITIAL_ADMINS --env development --repo Murmli/MurmliV2
   ```

## Konto löschen

`DELETE /v1/users/me` antwortet 204, wenn alles gelöscht ist. Die Schritte laufen ohne gemeinsame Transaktion, jeder ist wiederholbar ([#130](https://github.com/Murmli/MurmliV2/issues/130)):

1. Eigene Id zu `sub` lesen.
2. Löschvermerk (Better-Auth-ID, Zeitpunkt) schreiben.
3. Konto als „wird gelöscht“ markieren (`deletion_started_at`, `SyncAccountLifecycle.MarkDeletingAsync`), in einer Transaktion unter der Sperre seines persönlichen Bereichs im Abgleich. Von da an antwortet `/v1/sync` mit 410 `account-gone`, und kein Kommando legt mehr einen Bereich an ([sync.md](sync.md#kontolöschung)).
4. Den Anteil des Kontos an einer [Abo-Teilung](billing.md#abo-teilung) beenden (`SharedSubscriptionMembership.EndForDeletionAsync`, [#286](https://github.com/Murmli/MurmliV2/issues/286)): in einer Transaktion seine Beitritte löschen, in einer zweiten seine Mitgliedschaft beenden oder als Zahler die Abo-Teilung auflösen; Angebote von ihm und an es gehen damit.
5. Eigene geteilte Bereiche löschen (`SyncAccountLifecycle.DeleteOwnedScopesAsync`), je Bereich in einer eigenen Transaktion, samt Datensätzen, Löschmarkierungen und Mitgliedseinträgen.
6. Fremde Mitgliedschaften beenden (`SyncAccountLifecycle.EndMembershipsAsync`, [#131](https://github.com/Murmli/MurmliV2/issues/131)): erst in einer Transaktion unter der Sperre des persönlichen Bereichs die Bereiche aller Mitgliedseinträge des Kontos lesen, dann je Bereich in einer eigenen Transaktion unter dessen Sperre einen aktiven Eintrag ehemalig machen (ein offenes Angebot des Besitzes an das Konto endet mit ihm) und einen ehemaligen Eintrag löschen, auf den kein Datensatz verweist ([sync.md](sync.md#kontolöschung)).
7. Kunden bei RevenueCat löschen (`RevenueCatCustomerRemover.TryRemoveAsync`, [#283](https://github.com/Murmli/MurmliV2/issues/283)), mit der Konto-ID als Kennung ([billing.md](billing.md#anbindung-an-revenuecat)). Hat das Konto einen Abo-Stand, schreibt der Schritt vorher einen [Löschvermerk für RevenueCat](billing.md#löschvermerk-für-revenuecat). RevenueCat löscht erst danach, das Backend wartet nur die Annahme ab. 404 gilt als Erfolg, sobald auch die Suche keinen Kunden findet: Zu vielen Konten gibt es keinen, und ein früherer Versuch kann ihn schon gelöscht haben. Jede andere Antwort (auch 423, 429 und 404 bei der Suche oder beim Löschen eines Treffers), Timeout (`RevenueCat:RequestTimeout` je Aufruf) oder Verbindungsfehler ergeben 502 wie in Schritt 8, geloggt nur mit Statuscode oder Art des Fehlers und Konto-ID (`RevenueCatRequestFailed`); `auth` wird dann nicht aufgerufen, und das Konto bleibt markiert.
8. Nutzer in `auth` löschen (`POST /service/delete-user`, Timeout 10 s, ID im Body, damit sie nicht in Logs der HttpClientFactory und im HttpClient-Span landet). Kein 2xx, Timeout oder Verbindungsfehler ergeben 502, geloggt nur Statuscode bzw. Exception (`AuthUserDeletionFailed`), nie der Antwort-Body; das Konto bleibt markiert. `auth` antwortet auch für unbekannte IDs 204.
9. Einen neuen Löschvermerk mit dem Zeitpunkt nach der Löschung in `auth` schreiben, dann das Konto in `identity.users` löschen. Nutzerdaten folgen per `ON DELETE CASCADE`: der persönliche Bereich samt Datensätzen, die verarbeiteten Kommandos (`sync.processed_commands`), die Austritte (`sync.departures`), der Kontostand samt Chargen, Buchungen und den Korrekturen daran (`billing.balances`, auch unter 0, [billing.md](billing.md#löschung-und-sicherung)), mit ihm der Abo-Stand (`billing.subscriptions`, [billing.md](billing.md#abo-stand)), und was ein Abgleich parallel zur Markierung noch angelegt hat. Offene Aufträge des Bereinigens verlieren per `ON DELETE SET NULL` ihr Konto und enden bei ihrer nächsten Runde (`ai.item_refinements`, [ai.md](ai.md#aufträge)). Abbuchungen und Rückbuchungen, die das Konto als Mitglied einer [Abo-Teilung](billing.md#abo-teilung) ausgelöst hat, bleiben auf dem Kontostand des Zahlers und verlieren per `ON DELETE SET NULL` ihr auslösendes Konto ([billing.md](billing.md#löschung-und-sicherung)). Was das Konto im Admin-Bereich an Einstellungen geändert hat, bleibt im Protokoll (`billing.setting_changes`), per `ON DELETE SET NULL` ebenfalls ohne Konto ([billing.md](billing.md#protokoll)). Dasselbe gilt für seine Änderungen an den Preisen der KI (`ai.model_price_changes`, [ai.md](ai.md#preise-und-kosten)), an ihren Modellen (`ai.action_model_changes`, [ai.md](ai.md#modell-wechseln)) und an den Schlüsseln des KI-Anbieters (`ai.provider_key_changes`, [ai.md](ai.md#schlüssel-ändern)) und für seine Korrekturen an den Credits anderer Konten (`billing.corrections`, [billing.md](billing.md#korrekturen)). Die Zeilen zum Verbrauch der KI (`ai.usages`) bleiben, in der Datenbank ohne Weg zum Konto ([ai.md](ai.md#verbrauch)). Mitgliedseinträge des Kontos in fremden Bereichen sind nach Schritt 6 alle ehemalig und bestehen nur noch, solange ein Datensatz auf sie verweist; per `ON DELETE SET NULL` verlieren sie ihre Verbindung zum Konto ([#131](https://github.com/Murmli/MurmliV2/issues/131)). Bewusste Ausnahme von der Löschung der Nutzerdaten: Ihr letzter Anzeigename bleibt, solange ein Datensatz auf sie verweist, ohne Weg vom Namen oder von den Datensätzen zum Konto ([sync.md](sync.md#kontolöschung)). Zweite Ausnahme: Die Ereignisse von RevenueCat (`billing.revenuecat_events`) hängen an keinem Konto, ein noch nicht verarbeitetes enthält die Konto-ID, bis es verarbeitet ist oder seine Aufbewahrung endet ([billing.md](billing.md#ereignisse)). Dritte Ausnahme: Der Löschvermerk für RevenueCat (`billing.revenuecat_deletions`) trägt die Konto-ID über die Löschung hinaus, bis seine Frist endet ([billing.md](billing.md#löschvermerk-für-revenuecat)).
10. Vermerke aus `identity.deleted_users` älter als 24 Stunden löschen (weit über die rund 20 Minuten JWT-Gültigkeit).

Die Schritte 4 bis 10 sind `UserRegistry.CompleteDeletionAsync`. Daten außerhalb von Postgres löscht es ausdrücklich vor dem Aufruf von `auth`, derzeit den Kunden bei RevenueCat (Schritt 7). Offene Verbindungen des Live-Kanals im Speicher der API (nur Konto- und Geräte-ID) beendet jede Instanz, sobald die Markierung (Schritt 3) mit ihrer Meldung `gone` festgeschrieben ist ([sync.md](sync.md#mithören)); eine Verbindung, die ihr Konto vor der Markierung las und sich erst nach `gone` anmeldet, lehnt sie mit 410 `account-gone` ab, denn jede Instanz merkt sich die Konto-ID aus `gone` bis zur Höchstdauer einer Verbindung, danach verfällt sie von selbst. Verpasst eine Instanz die Meldung, weil ihr Mithören gerade ausgefallen ist, enden sie spätestens mit ihrer Höchstdauer ([sync.md](sync.md#dauer-und-herunterfahren)); der Anstoß nach dem Wiederverbinden führt die Geräte vorher zu einer Runde mit 410 `account-gone`.

Ein laufendes Store-Abo endet mit der Löschung nicht, weder bei Apple noch bei Google Play: Das Backend beendet nie ein Abo, die Person kündigt es selbst im Store ([#273](https://github.com/Murmli/MurmliV2/issues/273)).

Scheitert ein Schritt an einer Störung der Datenbank, auch an einer Sperre, die eine Abo-Teilung in Schritt 4 oder ein Bereich in Schritt 5 oder 6 nach den Wiederholungen nicht hergibt (`Sync:LockTimeout`), antworten `DELETE /v1/users/me` und der Abschluss in `GET /v1/users/me` über `DatabaseDisturbanceFilter` mit 503 `service-unavailable` und `Retry-After` ([api.md](api.md#anzeigename)). Scheitert ein Schritt nach der Markierung, bleibt das Konto markiert: `/v1/sync` antwortet mit 410, `GET /v1/users/me` mit 401. Die nächste Anmeldung (`GET /v1/users/me`) oder ein erneutes `DELETE /v1/users/me` schließt die Löschung ab, die Anmeldung antwortet danach mit 401, gleich wie RevenueCat und `auth` antworten. Für Nutzer, die nicht wiederkommen, und für einen Fehler in Schritt 9 nach der Löschung in `auth` (dann ist keine Anmeldung mehr möglich) schließt der [Aufräum-Lauf des Abgleichs](sync.md#aufbewahrung-und-aufräumen) sie ab: `StaleAccountDeletionContributor` ruft `CompleteDeletionAsync` für jedes Konto auf, das seit mehr als 10 Minuten markiert ist (die zuerst markierten zuerst, in Portionen zu `Sync:Cleanup:BatchSize`, bis keine mehr kommen, jedes Konto höchstens einmal je Lauf), mit `UserId` als Log-Scope, und loggt danach `StaleAccountDeletionCompleted` (2004, Information, `UserId`). Scheitert RevenueCat oder `auth` oder gibt die Abo-Teilung in Schritt 4 oder ein Bereich des Kontos in Schritt 5 oder 6 seine Sperre nicht rechtzeitig her (`Sync:LockTimeout`, auch nach den Wiederholungen, dann mit dem Log `StaleAccountDeletionDeferred`, 2006, Warning, `UserId`), bleibt das Konto bis zum nächsten Lauf markiert, und der Lauf macht mit den übrigen Konten weiter.

### Löschvermerk und `iat`

- Lokal geprüfte JWTs gelten bis `exp` plus 5 Minuten Clock Skew von JwtBearer, rund 20 Minuten. Ohne Vermerk legte `GET /v1/users/me` damit nach der Löschung sofort ein neues Konto an.
- Kein neues Konto, wenn ein Vermerk nicht vor dem `iat` des Tokens liegt (ohne `iat` genügt jeder Vermerk), ein vorhandenes Konto kommt immer, außer es ist als „wird gelöscht“ markiert: Dann schließt `GET /v1/users/me` die Löschung ab und antwortet mit 401 ([Konto löschen](#konto-löschen)). Ein JWT, das `auth` ausstellt, während das Konto markiert ist, legt danach kein Konto an: Der Vermerk aus Schritt 9 entsteht erst nach der Löschung in `auth` und liegt damit nach jedem `iat`, das der Nutzer noch vorzeigen kann.
- Restrisiko: Gab es beim Start der Löschung noch kein Konto, hinterlässt eine erste Kontoanlage parallel zur Löschung desselben Nutzers ein leeres Konto mit nur der Better-Auth-ID.

## Änderungen am Apple Account

Apple meldet per Server-to-Server-Benachrichtigung, wenn jemand Murmli in seinen Apple-Einstellungen trennt oder seinen Apple Account löscht ([#110](https://github.com/Murmli/MurmliV2/issues/110)). Die Adresse trägt ein Mensch bei Apple ein ([apple.md](apple.md#einrichtung-bei-apple)).

1. Apple schickt `{"payload":"<JWS>"}` an `POST /v1/apple/notifications` der API ([api.md](api.md#benachrichtigungen-von-apple)), ohne Anmeldung.
2. Die API reicht `payload` ungeprüft an `POST /service/apple-notification` in `auth` weiter (Service-Key, Timeout 10 s).
3. `auth` (`apple-notifications.ts`) prüft Signatur (RS256, Schlüssel von `https://appleid.apple.com/auth/keys`), Aussteller und Audience (Bundle-ID oder Services ID), sucht den Nutzer über seine Apple-ID (`sub`) und antwortet mit `{"userToDelete":"<Better-Auth-ID>"}` oder `null`.
4. Nennt `auth` einen Nutzer, löscht ihn die API wie bei [Konto löschen](#konto-löschen).

| Ereignis | Wirkung |
| --- | --- |
| `account-deleted`, `account-delete` (früherer Name in Apples Doku) | Konto samt allen Nutzerdaten gelöscht |
| `consent-revoked` | Sessions des Nutzers beendet, Konto und Verknüpfung bleiben: Eine neue Anmeldung mit Apple führt in dasselbe Konto. Das aktuelle JWT gilt wie beim Abmelden weiter, bis es abläuft |
| `email-enabled`, `email-disabled`, jedes andere, jedes zu einem unbekannten Nutzer | keine, Antwort 200 |

- `consent-revoked` beendet nur Sessions, die spätestens zum Zeitpunkt `event_time` entstanden sind. So beendet eine wiederholte oder verspätete Nachricht keine spätere Anmeldung. Fehlt `event_time` oder ist es unlesbar, gilt jetzt.
- Apple dokumentiert weder die Einheit von `event_time` (Werte über 1e11 liest `auth` als Millisekunden, sonst als Sekunden) noch, ob `events` ein Objekt oder dessen JSON als Text ist (`auth` nimmt beides an).
- Eine ungültige Nachricht ergibt 400 ohne Wirkung. Kann `auth` Apples Schlüssel nicht abrufen, antwortet es mit 500. Jede Antwort von `auth` außer 200 und 400, Timeout und Verbindungsfehler ergeben 502, geloggt nur mit Statuscode bzw. Exception (`AppleNotificationFailed`, 2018, Error), nie mit Body, `sub` oder `payload`.
- Apple dokumentiert keine erneute Zustellung, eine mit Fehler beantwortete Nachricht kann also verloren sein. Eine begonnene Verarbeitung läuft deshalb zu Ende, auch wenn Apple die Verbindung schließt, und eine nach der Markierung gescheiterte Löschung schließt der Aufräum-Lauf ab ([Konto löschen](#konto-löschen)).

## Logs und Telemetrie

Siehe [`auth`](telemetry.md#auth). Akzeptierte Ausnahme: Mit `Telemetry:RecordSensitiveData` (nur lokal und in Azure Dev, dort nur Testdaten) steht die Better-Auth-ID als SQL-Parameterwert in den EF-Core-Command-Logs der [Konto-Id-Abfrage](telemetry.md#konto-id) jeder angemeldeten Anfrage sowie der Anweisungen von Kontoanlage und Kontolöschung (Suche der Kontozeile, Löschvermerke, Löschen der Kontozeile), auch wenn der Aufräum-Lauf eine Löschung abschließt.

## Tests

- `TestTokens` signieren mit zufälligem symmetrischem Schlüssel über `SigningKeys` statt `MetadataAddress` (echter Prüfpfad ohne Metadatenabruf), `exp` und `nbf` aus der Systemuhr, die JwtBearer statt des `FakeTimeProvider` von `ApiHost` nutzt.
- ID-Tokens von Apple stellt `AppHostFixture.CreateAppleToken` für Audience und `sub` des Tests selbst aus, mit einem Schlüssel je Lauf. `apple-keys.mjs`, per `NODE_OPTIONS` vor dem Code von `auth` geladen, beantwortet dort nur den Abruf von Apples Schlüsseln, kein Test spricht mit Apple. So laufen die Anmeldung der App und die im Browser in `AuthenticationTests` bis zum JWT durch. Nur drei Tests fassen das Schema `better-auth` direkt an: Für die Verlängerung der Session altert einer sie dort, für ein gescheitertes Abmelden verhindert ein anderer kurz per Trigger, dass `auth` Sessions löscht, und für ein gescheitertes JWT benennt der dritte kurz die Tabelle der Anbieterkonten um.
- Benachrichtigungen von Apple signiert `AppHostFixture.CreateAppleNotification` mit demselben Schlüssel, `AuthenticationTests` schickt sie an die API und prüft ihre Wirkung bis in `auth`. Wie die API auf Antworten von `auth` reagiert, prüft `AppleNotificationEndpointsTests`.
- `AppHostFixture` startet `auth` mit einer [Liste der Umgebung](#liste-der-umgebung) aus erfundenen IDs, `AuthenticationTests` prüft damit den Weg von der Anmeldung bis zum Zugang. Eine unlesbare und eine fehlende Liste prüft es mit einem eigenen Prozess von `auth`, der vor jedem Zugriff auf die Datenbank endet. Wann die API die Angabe im JWT beachtet, prüft `UserEndpointsTests` mit `TestTokens`.
- Spans und Metriken von `ApiHost` auswerten: [telemetry.md](telemetry.md#tests).
- Tests einer Collection in `Murmli.Backend.Aspire.Tests` teilen eine `AppHostFixture`, damit Aspires npm-Installer nie parallel läuft.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| JWT lokal prüfen | Verworfen: Introspection per `get-session` (HTTP-Aufruf pro Anfrage, API fiele mit `auth` aus, doppelter Kaltstart bei Scale to Zero). Folge: Abmelden wirkt erst nach bis zu rund 20 Minuten (Ablauf des JWT). |
| Eigenes Discovery-Dokument in `auth` | JwtBearer lädt Schlüssel per Konfiguration nur über Discovery, Better Auth liefert nur `/api/auth/jwks`. Verworfen: Plugin oauth-provider (macht Better Auth zum OAuth-Server), eigener `ConfigurationManager` (Code statt Konfiguration). |
| Issuer `https://<auth-custom-domain>` statt der Adresse von `auth` aus Aspire (nur Publish-Mode) | Eine Adresse für App, Issuer und Discovery, unabhängig von der Standard-Domain der Umgebung. `AuthService__BaseAddress` der API bleibt die Adresse aus Aspire, ihre Aufrufe an `auth` hängen so nicht am Zertifikat der Custom Domain. |
| ES256 statt Better Auths Standard EdDSA | Microsoft.IdentityModel prüft kein EdDSA ([AzureAD/azure-activedirectory-identitymodel-extensions-for-dotnet#2426](https://github.com/AzureAD/azure-activedirectory-identitymodel-extensions-for-dotnet/issues/2426), offen), OKP-Schlüssel fielen still weg. Gespeicherte Schlüssel behalten ihren Algorithmus. |
| Nur Bindung von `Authentication:Schemes:Bearer` | Ein im Code ersetztes `TokenValidationParameters` verwirft Issuer, Audiences und `SigningKeys` der Bindung, der Delegate in `AddJwtBearer` läuft danach. |
| Eine Policy mit `RequireClaim("sub")` als Default- und Fallback-Policy | Die Fallback-Policy schützt jeden Endpunkt ohne eigene Auth-Metadaten, auch unbekannte Routen. Die Default-Policy gilt für explizites `RequireAuthorization()` bzw. `[Authorize]` und verlangte sonst nur einen angemeldeten Nutzer, `GetAuthUserId()` setzt aber `sub` voraus und wirft sonst. Benannte Policies, Rollen und eigene Policy-Instanzen ersetzen die Default-Policy und brauchen `RequireClaim("sub")` selbst. |
| `MapInboundClaims = false` | Sonst wird `sub` zu `ClaimTypes.NameIdentifier`, der Code liest `sub` direkt. |
| API ohne Zugriff auf Better Auths Tabellen | Hooks und Plugin-Logik (etwa künftiger Widerruf von Apple-Tokens) laufen nur in Better Auth. Nur Konvention: Über die gemeinsame Rolle `backend-identity` könnten `api` und `product-import` Passwort-Hashes und Sessions lesen, akzeptiertes Risiko. |
| Get-or-create über den Unique-Index, mehrere Löschvermerke pro Nutzer | EF Core 10 kann kein Upsert: Bei gleichzeitigen ersten Anfragen gewinnt ein Insert, die übrigen lesen nach der Unique Violation (nicht transient, kein Retry) das Konto. Das gilt nur für eine Verletzung auf `identity.users`: Konto und Startguthaben entstehen in einem `SaveChangesAsync`, eine Verletzung in `billing` ist ein Fehler. Nicht nur der Index auf `auth_user_id` zählt, weil die Wiederholung nach einem unklaren Commit zuerst den Primärschlüssel verletzt. EF Cores Error-Logs dazu sind erwartet und nicht unterdrückt. Doppelte Löschvermerke (doppeltes Tippen, Wiederholung) schaden nicht. |
| `Guid.NewGuid()` statt Version 7 | Version 7 trüge den Anlagezeitpunkt in der Id, die später auch Drittanbietern als pseudonyme Kennung dient. |
| Löschvermerk mit `iat` | Verworfen: bei der Kontoanlage in Better Auth prüfen, ob der Nutzer noch existiert, die API hat dort keinen Lesezugriff. |
| Löschen über `/service/delete-user` mit Service-Key | Verworfen: Better Auths `/delete-user` (`user.deleteUser`, braucht die Nutzer-Session, erlaubte Löschungen an der API vorbei), `remove-user` des Admin-Plugins (braucht Admin-Nutzer mit Passwort-Secret, öffnet Ban, Impersonation und Nutzerlisten am öffentlichen Ingress). |
| Die API nimmt Benachrichtigungen von Apple an, `auth` prüft sie ([#110](https://github.com/Murmli/MurmliV2/issues/110)) | Nur `auth` kennt die IDs der Anbieter, und nur die API löscht ein Konto ganz. Verworfen: `auth` nimmt an und ruft die API (bräuchte einen Weg von `auth` zur API samt eigenem Schutz, bisher ruft nur die API `auth`). |
| `auth` vor der Kontozeile, danach ein neuer Löschvermerk | Die markierte Zeile bleibt bis zur bestätigten Löschung in `auth` und ist das Signal, sie zu wiederholen; der Vermerk danach liegt nach jedem `iat`, das der Nutzer noch vorzeigen kann. Verworfen: `auth` zuletzt (ein Fehler dort ginge mit der Zeile verloren, und ein JWT aus der Zeit der Markierung legte zwischen dem Löschen der Zeile und dem Aufruf von `auth` ein neues Konto an). |
| Abo-Teilung als erster Schritt nach der Markierung | Scheitert ein späterer Schritt, hat das Konto schon keinen offenen Beitritt mehr, den ein Zahler noch sähe, und keine Mitglieder mehr, die über sein Abo Rechte hätten ([#286](https://github.com/Murmli/MurmliV2/issues/286)). Verworfen: nur per `ON DELETE CASCADE` mit der Zeile in `identity.users` (die Mitglieder bekämen keine Marke für ihren Kontostatus). |
| Kunde bei RevenueCat nach den Mitgliedschaften und vor `auth` | Das Konto bleibt markiert, bis auch RevenueCat die Löschung angenommen hat, und Anmeldung, erneutes `DELETE` und Aufräum-Lauf setzen sie fort. Verworfen: nach `auth` (scheiterte RevenueCat, könnte sich die Person nicht mehr anmelden, und nur der Aufräum-Lauf setzte die Löschung fort). |
| Markierung „wird gelöscht“ vor dem ersten Löschen (Schritt 3), unter der Sperre des persönlichen Bereichs | Ohne sie legte ein zweites Gerät mitten in der Löschung noch eine Liste an, die danach niemandem gehört ([#130](https://github.com/Murmli/MurmliV2/issues/130)); das Anlegen eines Wurzel-Datensatzes liest die Markierung nach derselben Sperre ([sync.md](sync.md#kontolöschung)). |
| Markiertes Konto bei `GET /v1/users/me`: Löschung abschließen, dann 401 | Scheitert ein Schritt, bleibt die Anmeldung der Weg, die Löschung zu wiederholen ([#50](https://github.com/Murmli/MurmliV2/issues/50)). Keine Altersgrenze: Jeder Schritt ist neben einem laufenden `DELETE` unschädlich (mehrere Vermerke sind erlaubt, doppeltes Löschen trifft 0 Zeilen, ein schon gelöschter Kunde bei RevenueCat zählt als Erfolg, `auth` antwortet für unbekannte IDs 204). Verworfen: 200 (die App meldete sich an, bekäme vom Abgleich 410, löschte alles und begänne von vorn), ein bloßes 401 (die Löschung hinge bis zum Aufräum-Lauf), Abschließen und danach Get-or-create (legte ein Konto für den gelöschten Better-Auth-Nutzer an). |
| Hängengebliebene Löschungen auch im Aufräum-Lauf, nach 10 Minuten | Der Nutzer hat die Löschung schon verlangt. Nutzer, die nie wiederkommen, und ein Fehler in Schritt 9 nach der Löschung in `auth` brauchen einen Weg ohne Anmeldung; die 10 Minuten lassen ein laufendes `DELETE` in Ruhe. Verworfen: nur der Aufräum-Lauf (der Nutzer wartete bis zum nächsten Lauf), nur Anmeldung und `DELETE` (Daten blieben für immer). |
| Hängengebliebene Löschungen in Portionen nach Markierung und Id, jedes Konto einmal je Lauf | Die Markierung ändert sich nach dem Setzen nie, die Reihenfolge ist fest; die nächste Portion beginnt nach dem letzten Konto der vorigen, so halten Konten, bei denen RevenueCat oder `auth` dauerhaft scheitert, die übrigen nicht auf. Verworfen: eine Portion je Lauf (scheiternde Konten blieben an ihrer Spitze), eine Liste übersprungener Konten wie bei abgehakten Artikeln (wächst mit jedem scheiternden Konto), Zähler der Versuche je Konto (braucht eine Spalte). |
| Tag der letzten Anfrage in `UserTelemetryMiddleware`, höchstens einmal am Tag | [#130](https://github.com/Murmli/MurmliV2/issues/130) zählt jede Anfrage, nicht nur den Abgleich; die Middleware hat das Konto ohnehin gelesen, das `UPDATE` mit Bedingung schreibt bei gleichzeitigen ersten Anfragen eines Tages nur einmal. Verworfen: nur im Abgleich, bei jeder Anfrage schreiben. |
| Löschung und Anlage in `auth` über `runWithTransaction` (`@better-auth/core/context`, deshalb direkte Dependency) | `internalAdapter.deleteUser` löscht in getrennten Statements, ein Fehler hinterließe einen nicht anmeldbaren Nutzer. Verworfen: `context.adapter.transaction`, `internalAdapter` nimmt die Transaktion nur aus `runWithTransaction` (AsyncLocalStorage). Jeder pg-Client braucht einen `error`-Listener, sonst beendet ein Verbindungsabbruch in offener Transaktion den Prozess. |
| Timeout von 10 s trotz Scale to Zero von `auth` | Akzeptiert: In Dev kann die erste Löschung nach einer Pause am Kaltstart scheitern (502, wiederholbar). Entschieden, noch nicht gebaut: Produktion mit mindestens einer Replica von `auth`, entfällt, sobald der AppHost das setzt. |
| Löschung ohne `RequestAborted` | Begonnene Löschungen laufen durch, auch wenn die App sofort schließt, ebenso ihr Abschluss in `GET /v1/users/me`. Ebenso der Abruf der Konto-Id in `UserTelemetryMiddleware` vor jedem Endpunkt, sonst begänne die Löschung nie (eine Index-Abfrage, Abbruch spart nichts). Verworfen: `RequestAborted` nur bei `DELETE` ignorieren (bei jedem neuen Endpunkt mitzudenken). |
| Telemetrie bleibt beim Löschen erhalten | Läuft mit der Aufbewahrungsfrist aus, die zufällige Id verliert mit dem Konto ihre Zuordnung. Verworfen: gezieltes Entfernen, unverhältnismäßig für pseudonyme Daten. |
| Zähler der Rate-Limits bleiben beim Löschen im Speicher | Sie enthalten nur Zählerstände zur eigenen Id und zu Geräte-IDs, ein neues Konto bekommt eine neue Id, und sie verfallen von selbst: die Fenster spätestens gut eine Minute nach der letzten gezählten Anfrage, Kommandos je Konto spätestens rund eine Stunde nach dem letzten Kommando. Verworfen: gezieltes Entfernen in `UserRegistry.CompleteDeletionAsync` (`PartitionedRateLimiter` kann einzelne Einträge nicht entfernen). |
| Nutzer in Azure per `npm run create-user`, Registrierung per E-Mail aus | Nur für Dev: ohne verdeckte Passworteingabe und E-Mail-Prüfung, Anmeldung nur mit anderen Clients (etwa Bruno), nie mit der App oder im Admin-Bereich. Entschieden, noch nicht gebaut: Produktion nur mit Apple und Google, entfällt, sobald sie läuft. Verworfen: Admin-Plugin, zeitweise offene Registrierung, lokales Skript gegen Postgres in Azure (Firewall lässt nur Azure zu). |
| In der App ID-Token aus nativem Dialog, Apple nur auf iOS, Google nur auf Android | Verworfen: Better Auths Redirect-Ablauf (braucht Client Secret, bei Apple aus Services ID und Schlüssel, und öffentliche Redirect-URL, öffnet Browser statt nativem Dialog). Apple auf Android ginge nur so (eigener Endpunkt in `auth`, Custom Tab), Google auf iOS bräuchte iOS-Client und GoogleSignIn-SDK. Folge: In der App sind Apple-Konten auf Android unerreichbar, Google-Konten auf iOS. Aus dem Browser nimmt `auth` beide an. |
| Antworten an den Admin-Bereich neu gebaut, nur für eine Allowlist (`admin.ts`) | Was dort nicht steht, erreicht kein Skript, auch nach einem Update von Better Auth. Verworfen: bekannte Felder aus den Antworten entfernen (übersähe `set-auth-token` an `GET /api/auth/token` bei einer Verlängerung), `disabledPaths` von Better Auth (träfe auch die App und hülfe nicht gegen den Header an `GET /api/auth/token`), ein eigener Pfad für den Browser (mehr Code, gleiche Wirkung), ein Proxy unter der Adresse des Admin-Bereichs (`GET`-Anfragen trügen dann keinen `Origin`, den `auth` prüfen könnte). |
| Cookie nur für `auth`, ohne `cookieCache` und `crossSubDomainCookies` | Mit `cookieCache` gälte eine beendete Session mit dem alten Cookie weiter, bis der Cache abläuft. `crossSubDomainCookies` schickte die Session auch an andere Hosts der Domain. Das Präfix ist `__Host-` statt `__Secure-`, dem Standard von Better Auth: Mit `__Secure-` könnte ein Skript auf einem anderen Host unter `murmli.de` dem Admin-Bereich eine eigene Session unterschieben. |
| Rollen als Spalte `roles` (`text[]`) auf `identity.users` | Aus dieser Zeile liest die API das Konto ohnehin bei jeder Anfrage: So wirkt ein Entzug sofort und ohne weitere Abfrage, und die Rollen verschwinden mit dem Konto. Eine Liste statt einer Ja/Nein-Spalte je Recht: Eine weitere Rolle braucht nur ihren Namen in `UserRole` und `ck_users_roles` und die Prüfung an ihren Endpunkten. Die Namen sind Konstanten statt eines Smart Enum: Nach einem Rollback scheiterte sonst jede Anfrage eines Kontos, dessen Rolle nur die neuere Version kennt. Verworfen: eine eigene Tabelle (mehr Arbeit je Anfrage und eine eigene Löschweitergabe, ohne Gewinn), Rollen im JWT (ein Entzug wirkte erst, wenn es abläuft), ASP.NET Core Identity (eine zweite Benutzerverwaltung neben Better Auth). |
| Rolle beim Anlegen des Kontos über eine Liste in `auth`, weitergereicht als `initial_admin` im JWT | Nur `auth` kennt Anbieter und ID einer Person, und das JWT kommt ohnehin von dort. Verworfen: Die API fragt `auth` beim Anlegen per HTTP (für jedes neue Konto ein Aufruf mehr und ein Weg mehr zu scheitern), die Liste in der API (sie kennt weder Anbieter noch ID und darf Better Auths Tabellen nicht lesen), eine Liste mit E-Mail-Adressen (Murmli speichert keine von Apple und Google), die Rolle im JWT als Berechtigung (wie in der Zeile darüber: ein Entzug wirkte erst, wenn es abläuft). |
| Kein Endpunkt und keine Seite zum Freischalten | Nur wer Zugriff auf die Datenbank oder die Secrets der Umgebung hat, schaltet frei ([#324](https://github.com/Murmli/MurmliV2/issues/324)). So kann kein Konto sich selbst oder ein anderes freischalten, auch keines, das schon Zugang hat. |
| Keine Scopes bei Apple, Platzhalter-E-Mail | Murmli braucht von Anbietern weder Name noch Bild noch E-Mail. Verworfen: Scope `email` bei Apple, er lieferte eine echte oder Relay-Adresse, die Murmli nicht nutzt. Als Name dient der Anzeigename der API ([Datenmodell](#datenmodell)); entschieden, noch nicht gebaut (entfällt mit dem Bau): ihn in der App frei wählen. Falls doch E-Mail nötig: neue Apple-Nutzer per Scope `email`, vorhandene in der App (Apple liefert Name und E-Mail nur bei der ersten Autorisierung), Google-Nutzer aus dem ID-Token (vorhandene ab nächster Anmeldung, nur mit `overrideUserInfoOnSignIn`). |
| Zufallsname `Murmli` mit vier Ziffern | Sprachneutral, weil die Sprache bei der Kontoanlage unbekannt ist, immer gültig und nie anstößig. Verworfen: Tiernamen mit Ziffern (deutsch auch für englische Nutzer, braucht eine geprüfte Wortliste). |
| Google ohne Nonce, im Browser auch Apple | In der App: Nur `init` nimmt einen Nonce an, laut Vertrag von `google_sign_in` genau einmal aufgerufen (`google_sign_in_android` 7.2.19 prüft das nicht), alle Anmeldungen bis zum Neustart trügen denselben. Wiederverwendung verhinderte er ohnehin nicht ([oben](#apple-und-google)), im Browser wäre er deshalb nur Aufwand ohne Schutz. |
| Keine ID-Tokens der Anbieter speichern | Googles ID-Token trägt E-Mail, Name und Bild. Gelesen wird das gespeicherte nur von `createEndSessionURL` (unterstützt kein eingebauter Provider), `/refresh-token` (braucht ein Refresh-Token, der native Ablauf speichert keins) und `/get-access-token` (gibt es nur zurück, die App nutzt es nicht). Verworfen: `account.encryptOAuthTokens`, verschlüsselt in Better Auth 1.7.25 kein `idToken`. |
| Authorization Code von Apple vorerst nicht eingelöst | Einlösen gegen ein Refresh-Token braucht Schlüssel und Client Secret, Better Auths Identity-Token-Weg kann es nicht. Bis dahin lassen sich Konten nur in den Apple-Einstellungen trennen. Entschieden, noch nicht gebaut: Einlösen mit [#51](https://github.com/Murmli/MurmliV2/issues/51), dann entfällt die Zeile. |
| `--omit=dev` nur im Publish-Mode | Aspire 13.6.5 erzeugt für `AddNodeApp` keine eigene Stage für Produktions-Abhängigkeiten. Verworfen: eigenes Dockerfile in `src/auth` (schaltet die Generierung ab), `WithDockerfileBuilder` (experimentell). |
