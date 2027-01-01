# API

Lokal lauscht die API über das Launch-Profil `http` fest auf Port 5020, damit lokale Clients eine stabile Adresse haben (etwa der Flavor `local`, siehe [app.md](app.md#flavors)).

## Pipeline

1. `UseCors`. `UseApi` ruft es wie `UseAuthentication` und `UseAuthorization` selbst auf, nur `UseRouting` fügt `WebApplication` davor ein (im Environment `Development` davor noch die Developer Exception Page). CORS gibt allein die Adresse des Admin-Bereichs frei ([authentication.md](authentication.md#anmeldung-im-browser)) und steht vorn, weil ein Preflight kein Token trägt: Überließe `UseApi` Authentifizierung und Autorisierung `WebApplication`, liefen sie vor `UseCors`, und jeder Preflight endete mit 401. So trägt auch eine 401 die Freigabe, ohne die der Admin-Bereich ihren Status nicht lesen könnte.
2. `AppVersionMiddleware`: Nennt die Anfrage eine App mit einer zu alten Version, endet sie hier mit 403 `app-version-unsupported` ([Mindestversion der App](#mindestversion-der-app)).
3. `UseAuthentication` und `UseAuthorization`. Geschützte Endpunkte ohne Anmeldung enden hier mit 401.
4. `UserTelemetryMiddleware` (siehe [telemetry.md](telemetry.md#konto-id)). Gibt es ein Konto, setzt sie `UserId` an Request-Span und Log-Scope, schreibt dann höchstens einmal am Tag den Tag der letzten Anfrage, vergibt einem Konto ohne Anzeigenamen einen, außer es ist als „wird gelöscht“ markiert (beides [authentication.md](authentication.md#datenmodell)), und legt das `AccountFeature` (Konto-Id, ob die Löschung des Kontos begonnen hat und ob es [Zugang zum Admin-Bereich](authentication.md#zugang-zum-admin-bereich) hat) an die Anfrage; `/v1/sync` liest das Konto nur daraus. Scheitert der Abruf der Konto-Id, das Schreiben des Tags oder die Vergabe des Namens an einer Störung der Datenbank (Retries erschöpft, transienter Npgsql-Fehler, Timeout), antwortet sie mit 503 als Problem Details mit `type` `tag:murmli.de,2026:service-unavailable` und einem `Retry-After` (zufällig zwischen `Database:UnavailableRetryAfter` und dem Doppelten, Standard 10 s) und loggt `DatabaseUnavailable`; scheitert einer dieser Schritte an einer anderen Exception, loggt sie `AccountResolutionFailed` (2005, Error mit Exception) und antwortet über den `IProblemDetailsService` wie `UseExceptionHandler()` in Schritt 5 mit 500. `UserId` tragen beide Logs nur beim Schreiben des Tags und bei der Vergabe des Namens.
5. `UseExceptionHandler()` loggt unbehandelte Exceptions mit `UserId` und antwortet mit 500 als Problem Details (mit `traceId`, ohne Details der Exception). Ohne JSON im `Accept`-Header bleibt die 500-Antwort ohne Body.
6. `AdminAccessMiddleware`, nur für Pfade unter `/v1/admin`: Ohne Zugang endet die Anfrage hier mit 403 `admin-access-missing` ([Admin-Bereich](#admin-bereich)).
7. Die Endpunkte.

`GET /app-version` durchläuft keinen dieser Schritte, `ShortCircuit()` führt es schon im Routing aus.

Exceptions in Schritt 3 (Authentifizierung und Autorisierung) behandelt Kestrel: 500 ohne Body, Log ohne `UserId`, lokal die Developer Exception Page.

Der Live-Kanal ([Live-Kanal](#live-kanal)) antwortet mit einem Strom, der lange nach dem Durchlaufen der Pipeline weiterläuft. Bricht das Gerät ihn ab oder scheitert ein Schreiben, endet er still, ohne `UnhandledException`; nach dem Beginn der Antwort könnte `UseExceptionHandler()` ohnehin keine 500 mehr schreiben.

## Versionierung

Der Pfad trägt die Major-Version (`/v1/...`), weil alte App-Versionen aus den Stores noch lange mit der API sprechen. Clients ignorieren unbekannte Felder, deshalb sind neue Felder rückwärtskompatibel. Ohne Version gibt es nur `/health`, [`GET /app-version`](#mindestversion-der-app) und das [OpenAPI-Dokument](#openapi-dokument). Andere Pfade ohne Version sind unbekannte Routen: ohne Anmeldung 401 (die Fallback-Policy gilt auch für unbekannte Routen), mit Anmeldung 404.

## OpenAPI-Dokument

- `/openapi/v1.json` (OpenAPI 3.2) beschreibt automatisch alle Endpunkte unter `/v1` außer `POST /v1/revenuecat/events` (`ExcludeFromDescription`, ihn ruft nur RevenueCat auf), `/health` und `GET /app-version` nicht. Es dient derzeit dazu, einen Client-Generator für Flutter auszuprobieren.
- Eingeschaltet nur lokal und in Azure Dev (`OpenApi:Enabled`, vom AppHost als `OpenApi__Enabled` weitergereicht), dort ohne Anmeldung erreichbar. Sonst ist die Route nicht gemappt (401 bzw. 404 wie bei Pfaden ohne Version).
- `/v1/sync` deklariert Anfrage, Antwort und Problem-Typen ausdrücklich (`Accepts`, `Produces`, `ProducesProblem`), weil der Endpunkt den Body selbst liest und ein eigenes `IResult` zurückgibt; Kommandos und `fields` sind darin freie Objekte, die Felder je Datentyp stehen in [sync.md](sync.md).
- `PUT /v1/users/me/display-name` deklariert Antwort und Problem-Typen ausdrücklich (`Produces`, `ProducesProblem`), weil der Handler `IResult` zurückgibt; den Body (`DisplayNameRequest`) beschreibt das Binding von Minimal API selbst.
- Die Endpunkte des Teilens ([Teilen](#teilen)) und der [Abo-Teilung](#abo-teilung) deklarieren Antworten und Problem-Typen aus demselben Grund ausdrücklich, 410 und 429 gemeinsam an ihrer Gruppe `sharingEndpoints` in `UseApi`; den Body von Vorschau und Beitritt (`InvitationSecretRequest`, beim Beitritt zur Abo-Teilung `SharedSubscriptionJoinRequest`) und den Header `Murmli-Operation-Id` beschreibt das Binding von Minimal API selbst.
- `GET /v1/sync/live` deklariert den Strom als `Produces<string>` mit `text/event-stream` und die Problem-Typen 400, 410 und 429 ausdrücklich (`ProducesProblem`), weil der Handler ein eigenes `IResult` zurückgibt; die Ereignisse beschreibt nur die Beschreibung des Endpunkts mit dem Verweis auf [sync.md](sync.md#live-kanal). Ohne Typ schriebe `Produces` keinen Inhalt mit `text/event-stream` ins Dokument.
- `GET /v1/credits`, `GET /v1/credits/bookings` ([Credits](#credits)) und `POST /v1/users/me/purchases` ([Abo](#abo)) deklarieren Antworten und Problem-Typen aus demselben Grund ausdrücklich; den Query-Parameter `cursor` beschreibt das Binding von Minimal API selbst.
- `GET` und `DELETE /v1/users/me` deklarieren selbst nichts, ihre Antworten beschreiben die Rückgabetypen ihrer Handler, bei `DELETE` 204 und 200 mit `appleRevocationFailed` ([authentication.md](authentication.md#konto-löschen)); die 502 von `DELETE` fehlt im Dokument, weil `TypedResults.Problem` keine Metadaten trägt.
- Die 503 von `DatabaseDisturbanceFilter` deklariert die Gruppe `databaseEndpoints` in `UseApi` ([Anzeigename](#anzeigename)), nie der einzelne Endpunkt.
- Die Endpunkte des [Admin-Bereichs](#admin-bereich) stehen auch darin und sind so in Dev ohne Anmeldung zu lesen. Das ist hingenommen: Das Repo ist öffentlich, mehr verrät das Dokument nicht, und jeder Endpunkt bleibt geschützt. Ihre 403 deklariert die Gruppe `adminEndpoints`, nie der einzelne Endpunkt.

## Mindestversion der App

Je Plattform lässt sich festlegen, welche Version der App mindestens nötig ist ([Mindestversionen festlegen](#mindestversionen-festlegen)), ältere lehnt die API ab ([#512](https://github.com/Murmli/MurmliV2/issues/512)). Plattform und Version nennt die App in zwei Headern. Bis [#69](https://github.com/Murmli/MurmliV2/issues/69) gebaut ist, sendet sie keine App, und die API lehnt niemanden ab.

| Header | Inhalt |
| --- | --- |
| `Murmli-App-Platform` | `ios` oder `android`, ohne Rücksicht auf Groß- und Kleinschreibung |
| `Murmli-App-Version` | die Version ohne Build-Nummer: genau drei Zahlen ohne führende Nullen, etwa `1.10.0`; verglichen wird Zahl für Zahl, `1.9.0` ist also älter als `1.10.0` |

`GET /app-version` beantwortet mit diesen Headern, ob die App noch unterstützt wird, auch ohne oder mit abgelaufener Anmeldung. Keine der Antworten darf ein Cache speichern (`Cache-Control: no-store`):

| Status | Body | Bedeutung |
| --- | --- | --- |
| 200 | `{"isSupported":true}` oder `{"isSupported":false}` | Die Version wird unterstützt oder ist älter als die Mindestversion ihrer Plattform; ohne Mindestversion wird jede unterstützt |
| 400 | `invalid-request` | Ein Header fehlt oder ist nicht lesbar |
| 503 | `service-unavailable` mit `Retry-After` | Die Mindestversionen sind gerade nicht lesbar |

Jede andere Anfrage mit einer zu alten Version endet mit 403 `app-version-unsupported`, noch vor der Prüfung der Anmeldung und ohne dass die API etwas verarbeitet. Das gilt wörtlich für jede, auch für `/health`, unbekannte Pfade, das OpenAPI-Dokument, alles unter `/v1/admin` und `POST /v1/revenuecat/events`. Eine Anfrage, der ein Header fehlt oder deren Header nicht lesbar sind, lehnt die API deswegen nie ab: Der Admin-Bereich, RevenueCat und `auth` senden keine. Eine offene Verbindung des [Live-Kanals](#live-kanal) endet durch eine neue Mindestversion nicht, erst die nächste Anfrage der App.

Die Mindestversionen hält jede Instanz im Speicher (`MinimumAppVersionReader`) und liest sie erst, wenn eine Anfrage mit lesbaren Headern sie braucht:

- Gelesene Werte gelten 60 Sekunden, gezählt ab dem Beginn der Abfrage. Solange die Datenbank antwortet, gilt eine Änderung deshalb nach spätestens 60 Sekunden überall. Gleichzeitige Anfragen teilen sich eine Abfrage.
- Scheitert die Abfrage, lehnt die API niemanden ab, auch nicht nach den zuletzt gelesenen Werten, und `GET /app-version` antwortet mit 503. Der nächste Versuch beginnt frühestens 10 Sekunden nach dem Beginn des gescheiterten, eine Änderung gilt also erst, wenn wieder einer gelingt.
- Ein Versuch dauert höchstens 5 Sekunden, auch wenn die Datenbank gar nicht mehr antwortet. Auf sein Ende warten nur Anfragen mit lesbaren Headern, die bis dahin ankommen, spätere laufen bis zum nächsten Versuch sofort weiter.
- Ein einziger gespeicherter Wert, der keine Version in dieser Form ist, zählt wie eine gescheiterte Abfrage und setzt die Prüfung für beide Plattformen aus. Ersetzen lässt er sich wie jeder andere ([Mindestversionen festlegen](#mindestversionen-festlegen)).

## Produktsuche

`GET /v1/products?search=<Begriff>`, Regeln der Abfrage siehe [database.md](database.md#produktsuche-und-extensions). Hat kein Wort mindestens 3 Zeichen, antwortet die API mit 400 (Validation Problem mit `errors.search`).

Höchstens 25 Treffer, jede Stufe entscheidet nur bei Gleichstand der vorigen ([#74](https://github.com/Murmli/MurmliV2/issues/74)):

1. Treffer über den Code, auch ohne Nährwerte.
2. Mit Kalorienwert vor ohne.
3. Mehr ausgefüllte Nährwerte (von 8) vor weniger.
4. Name beginnt mit dem Suchbegriff.
5. Höherer `popularity_key` vor niedrigerem, ohne gilt als niedrigster.
6. Name, dann Code.

Thekenartikel brauchen keine eigene Regel: Ihr Code wechselt mit jeder Packung und meist fehlen Nährwerte, sie rutschen ohnehin nach hinten.

## Anzeigename

`PUT /v1/users/me/display-name` mit dem Body `{"displayName":"Anna"}` setzt oder bestätigt den Anzeigenamen des Kontos ([authentication.md](authentication.md#datenmodell)) und antwortet mit 200 und dem Body von `GET /v1/users/me`: `id`, `displayName` in der gespeicherten Form und `displayNameConfirmed`, hier immer `true`. Den Body bindet Minimal API (`DisplayNameRequest`); syntaktisch kaputtes JSON beantwortet deshalb das Framework mit 400 ohne Problem-Typ, bevor der Handler läuft, ebenso ein maskiertes einzelnes Surrogat (etwa `\uD800`), das `System.Text.Json` nicht als String liest. Der Handler prüft in dieser Reihenfolge:

1. Konto aus dem `AccountFeature`: Fehlt es oder hat die Löschung des Kontos begonnen, 410 `account-gone`.
2. Fehlt der Body oder `displayName`, 400 `invalid-request`.
3. `DisplayNames.TryNormalize`: Ein einzelnes Surrogat und das Nichtzeichen U+FFFE sind `invalidCharacters` (vor dem Normalisieren, das an beiden scheitern würde). Danach Normalform C und `Trim()` (Leerraum nach Unicode), dann: leer ist `empty`, mehr als 40 UTF-16-Einheiten `tooLong`, Steuerzeichen (Cc), Zeilen- und Absatztrenner (Zl, Zp) und die Zeichen für Schreibrichtung (U+202A bis U+202E, U+2066 bis U+2069) sind `invalidCharacters`. Sonst lehnt die Prüfung nichts ab, auch keine übrigen Formatzeichen (Cf) und keine nicht zugewiesenen Zeichen (Cn): Emoji-Sequenzen mit ZWJ, Flaggen aus Tag-Zeichen und Emoji, die die Laufzeit noch nicht kennt, gehen durch. Gespeichert wird die normalisierte Form. Scheitert die Prüfung, 400 `display-name-invalid` mit dem Grund im Feld `reason`; `offensive` ist für eine spätere Prüfung reserviert, derzeit prüft der Server nicht auf anstößige Namen.
4. `SyncAccountLifecycle.ChangeDisplayNameAsync` ([sync.md](sync.md#anzeigename-des-kontos)): Ein unveränderter Name wird nur bestätigt und zählt nicht als Änderung. Ein anderer Name bekommt bei einem [gesperrten Konto](authentication.md#konto-sperren) 403 `account-locked`. Sonst zählt er gegen die Grenze je UTC-Tag (`Sync:MaxDisplayNameChangesPerDay`, Standard 5, der Tag aus dem `TimeProvider`), die `identity.users` unter der Sperre des persönlichen Bereichs zählt ([authentication.md](authentication.md#datenmodell)). Ist sie erreicht, 409 `display-name-change-limit-reached` mit dem Feld `nextChangeAt` (Unix-Millisekunden, die nächste Mitternacht UTC); wird das Konto währenddessen gelöscht, 410 `account-gone`.

Nach dem Commit übernimmt der Kern den Namen in die aktiven Mitgliedseinträge des Kontos ([sync.md](sync.md#bereiche-und-mitglieder)), auch bei unverändertem Namen. Scheitert diese Übernahme an einer Störung der Datenbank, etwa an einer Sperre, bleibt der Name gesetzt und der Endpunkt antwortet mit 503; dieselbe Anfrage noch einmal holt die Übernahme nach, ohne als Änderung zu zählen. Der Handler gibt dem Kern `CancellationToken.None` mit, damit eine abgebrochene Verbindung die Übernahme nicht mittendrin beendet.

Störungen der Datenbank (`IsDatabaseDisturbance()`, auch eine Sperre nach erschöpften Retries) fängt der Endpunktfilter `DatabaseDisturbanceFilter` (`Murmli.Backend.Api/Database`, per `AddEndpointFilter` an der Gruppe `databaseEndpoints` in `UseApi`): Er loggt `DatabaseUnavailable` (2003, Warning mit Exception und `UserId`) und antwortet mit `ServiceUnavailableProblem` wie die `UserTelemetryMiddleware` ([Pipeline](#pipeline)). In der Gruppe liegen alle Endpunkte unter `/v1` außer `/v1/products`, `/v1/sync`, das Störungen selbst behandelt, und `/v1/sync/live`. Als Endpunktfilter, nicht als `IExceptionHandler`, lässt er `ExceptionHandlerOptions.SuppressDiagnosticsCallback` unberührt.

## Teilen

Einladungen in geteilte Bereiche, der Beitritt über sie, das Ende von Mitgliedschaften sowie Angebot und Wechsel des Besitzes ([#129](https://github.com/Murmli/MurmliV2/issues/129), [#143](https://github.com/Murmli/MurmliV2/issues/143)), die Regeln des Kerns stehen in [sync.md](sync.md#mitgliedschaft). Die Endpunkte liegen in `Murmli.Backend.Api/Sharing` (`SharingEndpoints`); Zeiten sind Unix-Millisekunden, Konto-IDs stehen in keiner Anfrage und keiner Antwort.

| Methode und Pfad | Antwort | Rate-Limit |
| --- | --- | --- |
| `POST /v1/scopes/{scopeId}/invitations` | 200 `{"invitationId":"…","link":"https://dev.murmli.de/invite#<Geheimnis>","expiresAt":1764417600000}` | Einladungen |
| `GET /v1/scopes/{scopeId}/invitations` | 200 `{"invitations":[{"invitationId":"…","expiresAt":1764417600000}],"serverTime":1764414000000}`: die gültigen Einladungen (weder beendet noch abgelaufen) nach ihrem Ablauf, `serverTime` ist die Uhr des Servers | übrige Vorgänge |
| `DELETE /v1/scopes/{scopeId}/invitations/{invitationId}` | 204, auch für eine schon beendete, abgelaufene oder unbekannte Einladung | übrige Vorgänge |
| `POST /v1/invitations/preview` mit `{"secret":"<Geheimnis>"}` | 200 `{"kind":"shoppingList","label":"Wocheneinkauf","ownerName":"Anna","isMember":false}`: Art und Bezeichnung des Bereichs, Anzeigename des Besitzers und ob das Konto schon Mitglied ist (dann auch nach dem Ende der Einladung, bis das Aufräumen sie entfernt, [sync.md](sync.md#mitgliedschaft)) | Vorschau und Beitritt |
| `POST /v1/invitations/join` mit `{"secret":"<Geheimnis>"}` und Vorgangs-ID | 200 `{"scopeId":"…"}`, auch wenn das Konto schon Mitglied oder Besitzer ist, dann auch nach dem Ende der Einladung, bis das Aufräumen sie entfernt | Vorschau und Beitritt |
| `DELETE /v1/scopes/{scopeId}/members/{memberId}` mit Vorgangs-ID | 204: Der Besitzer entfernt das Mitglied mit der Mitglieds-ID aus `members`, alle offenen Einladungen des Bereichs enden | übrige Vorgänge |
| `POST /v1/scopes/{scopeId}/leave` mit Vorgangs-ID | 204: Das Konto verlässt den Bereich, Einladungen bleiben gültig | übrige Vorgänge |
| `POST /v1/scopes/{scopeId}/end-sharing` mit Vorgangs-ID | 204: Der Besitzer entfernt alle Mitglieder, alle offenen Einladungen des Bereichs enden; der Bereich bleibt mit seinen Datensätzen | übrige Vorgänge |
| `PUT /v1/scopes/{scopeId}/ownership-offer` mit `{"memberId":"…"}` und Vorgangs-ID | 204, auch wenn das Mitglied das Angebot schon hält: Der Besitzer bietet dem Mitglied mit der Mitglieds-ID aus `members` den Besitz an und ersetzt ein offenes Angebot an ein anderes Mitglied ([sync.md](sync.md#besitzwechsel)) | übrige Vorgänge |
| `DELETE /v1/scopes/{scopeId}/ownership-offer` mit Vorgangs-ID | 204: Der Besitzer zieht das offene Angebot zurück, auch wenn es keines gibt | übrige Vorgänge |
| `POST /v1/scopes/{scopeId}/ownership-offer/accept` mit Vorgangs-ID | 204: Das Mitglied nimmt das Angebot an sich an und wird Besitzer, der bisherige Besitzer bleibt als Mitglied, alle offenen Einladungen des Bereichs enden ([sync.md](sync.md#besitzwechsel)) | übrige Vorgänge |
| `POST /v1/scopes/{scopeId}/ownership-offer/decline` mit Vorgangs-ID | 204: Das Mitglied lehnt das Angebot an sich ab, auch wenn es keines hält | übrige Vorgänge |

Jeder Handler prüft in dieser Reihenfolge:

1. Konto aus dem `AccountFeature`: Fehlt es oder hat die Löschung des Kontos begonnen, 410 `account-gone`.
2. Nur bei Vorgängen an der Mitgliedschaft (Beitritt, Mitglied entfernen, Verlassen, Teilen beenden, Besitz anbieten, Angebot zurückziehen, Angebot annehmen, Angebot ablehnen): Der Header `Murmli-Operation-Id` (`SharingEndpoints.OperationIdHeader`) muss eine UUID der Version 4 im Format `D` sein (mit Bindestrichen, ohne Klammern), sonst 400 `invalid-request`.
3. Rate-Limit über `SharingRateLimiter`, sonst 429 `rate-limited`.
4. Nur bei Vorschau und Beitritt: Fehlt der Body oder `secret`, 400 `invalid-request`; ist `secret` nicht genau 43 Zeichen Base64url, die genau 32 Bytes ergeben (`InvitationLinks.TryHash`), 404 `invitation-not-found`. Nur beim Anbieten des Besitzes: Fehlt der Body oder `memberId`, 400 `invalid-request`.
5. Kern (`SyncMembership`); `SharingProblems.FromRejection` übersetzt seine Ablehnung: Gibt es den Bereich nicht, ist er persönlich oder hat das Konto dort keinen aktiven Mitgliedseintrag, 404 `scope-not-found` (so erfährt niemand außerhalb, ob es den Bereich gibt), beim Annehmen eines Angebots ebenso, wenn die Löschung des Kontos des Besitzers begonnen hat; ist das Konto Mitglied, aber nicht Besitzer, 403 `not-scope-owner`; darf der Besitzer nicht einladen, 403 `account-may-not-share`; ist der Eintrag beim Entfernen oder beim Anbieten des Besitzes unbekannt, ehemalig oder der des Besitzers, 404 `member-not-found`; will der Besitzer verlassen, 409 `owner-cannot-leave`; hat der Bereich beim Erzeugen schon `Sync:Membership:MaxValidInvitationsPerScope` gültige Einladungen, 409 `invitation-limit-reached`; ist die Einladung unbekannt, beendet oder schon entfernt, 404 `invitation-not-found`, abgelaufen 410 `invitation-expired`; ist das Konto beim Beitritt [gesperrt](authentication.md#konto-sperren), 403 `account-locked` (die Vorschau zeigt den Bereich trotzdem); ist der Bereich voll, 409 `scope-full`; belegt das Konto beim Beitritt oder beim Anbieten des Besitzes schon `Sync:Membership:MaxForeignScopesPerAccount` Plätze fremder Bereiche (ein offenes Angebot in einem eigenen Bereich belegt einen, [sync.md](sync.md#besitzwechsel)), 409 `membership-limit-reached`; hält das Konto beim Annehmen kein Angebot, 404 `ownership-offer-not-found`; darf es keinen Besitz übernehmen, 403 `account-may-not-take-over-ownership`, das Angebot bleibt offen; besitzt es schon so viele Bereiche der Art, wie die Grenze eigener Bereiche erlaubt, 409 `owned-scope-limit-reached`, das Angebot bleibt offen; wird das Konto während des Vorgangs gelöscht, 410 `account-gone`; ist unter der Vorgangs-ID schon etwas anderes gespeichert, 400 `invalid-request`.

Eine ID im Pfad, die keine UUID ist, beantwortet das Binding von Minimal API mit 400 ohne Problem-Typ, bevor der Handler läuft. Die Bodys von Vorschau und Beitritt (`InvitationSecretRequest`) und vom Anbieten des Besitzes (`OwnershipOfferRequest`) bindet ebenfalls Minimal API; syntaktisch kaputtes JSON und eine `memberId`, die keine UUID ist, beantwortet das Framework mit 400 ohne Problem-Typ, vor jeder Prüfung des Handlers.

Vorgänge an der Mitgliedschaft tragen eine Vorgangs-ID im Header `Murmli-Operation-Id`, die die App je Nutzeraktion zufällig erzeugt. Der Kern speichert das Ergebnis jeder ID je Konto und führt sie nicht erneut aus, solange es gespeichert ist ([sync.md](sync.md#beitritt), [sync.md](sync.md#ende-einer-mitgliedschaft)): Eine Wiederholung mit derselben ID bekommt denselben Status und Body bzw. Problem-Typ wie die erste Antwort, auch nachdem die Einladung beendet ist oder ein entferntes Mitglied wieder beigetreten ist; dieselbe ID für einen anderen Vorgang oder Bereich ist 400 `invalid-request`, außer beim Beitritt: Ist unter der ID schon ein Beitritt gespeichert, bekommt jeder Beitritt mit ihr dessen Antwort, auch mit dem Geheimnis einer Einladung in einen anderen Bereich. Die gespeicherten Ergebnisse entfernt das Aufräumen wie Kommando-IDs ([sync.md](sync.md#aufbewahrung-und-aufräumen)), danach gilt eine Wiederholung als neuer Vorgang. Für die App gilt:

- Dieselbe ID nur nach ausgebliebener Antwort oder einer 5xx wiederverwenden; eine 503 rollt alles zurück, gespeichert ist dann nichts.
- Nach jeder 4xx ist der nächste Versuch eine neue Nutzeraktion mit neuer ID, etwa nach `invitation-expired` ein neuer Link. Mit der alten ID bekäme sie die gespeicherte Ablehnung zurück.
- Nicht gespeichert sind Ablehnungen vor dem Kern (Header, Body, Geheimnis, Rate-Limit), eine unbekannte Einladung, ein gelöschtes Konto und eine ID, unter der schon etwas anderes gespeichert ist; eine Wiederholung prüft sie neu.
- Nach 403 `account-may-not-share`, `account-may-not-take-over-ownership` oder `account-locked` läuft erst eine Runde des Abgleichs, dann wählt die App den Text nach dem [Kontostatus](sync.md#kontostatus): Hat sich die Antwort nur durch die Zeit geändert, zeigt der gespeicherte Kontostatus noch die alte. Die Endpunkte des Teilens schreiben ihn nicht neu, das tut erst der Abgleich. `account-locked` wertet die App noch nicht aus ([#498](https://github.com/Murmli/MurmliV2/issues/498)), sie meldet es als allgemeinen Fehler.

Für jede Einladung erzeugt `InvitationLinks.Create` ein Geheimnis aus 32 zufälligen Bytes und den Link mit dem Pfad, den der Endpunkt übergibt; der Kern bekommt und speichert nur den SHA-256 des Geheimnisses. Vorschau und Beitritt bekommen das Geheimnis nur im Body, `InvitationLinks.TryHash` hasht es, und der Kern sucht die Einladung über den Hash. Der Link ist `https://<Host>/invite#<Geheimnis>` mit dem Host aus `Sharing:InvitationLinkBaseAddress` und dem Geheimnis als Base64url ohne Padding (43 Zeichen) im Fragment, das Clients nie an einen Server senden; Einladungen in eine [Abo-Teilung](#abo-teilung) haben den Pfad `/family`. Das Geheimnis steht nie in Pfad oder Query, in Logs, Span-Attributen, Metriken oder Meldungen von Exceptions und nie als SQL-Parameter. Den Link gibt es nur in der Antwort auf das Erzeugen, danach kann ihn auch der Server nicht mehr bilden. `Sharing:InvitationLinkBaseAddress` ist Pflicht und eine absolute `https`-Adresse mit dem Pfad `/`, ohne Query und Fragment (`SharingOptionsValidator`), sonst startet die API nicht; der AppHost reicht sie aus seiner Konfiguration weiter, lokal und in Dev `https://dev.murmli.de` ([azure.md](azure.md#umgebungen-und-deploy)).

Die Rate-Limits hält `SharingRateLimiter` (Singleton in `Murmli.Backend.Api/Sharing`) wie `SyncRateLimiter` ([Abgleich](#abgleich)) in `PartitionedRateLimiter` mit festen Fenstern je Konto, Erlaubnisse nur per `AttemptAcquire` ohne Warteschlange: für das Erzeugen von Einladungen `Sharing:RateLimits:InvitationsPerHour` Erlaubnisse je Stunde (Standard 20), für Vorschau und Beitritt zusammen `Sharing:RateLimits:InvitationUsesPerMinute` je Minute (Standard 30), für die übrigen Endpunkte des Teilens `Sharing:RateLimits:OperationsPerMinute` je Minute (Standard 60), je 1 bis 1.000.000. Die Endpunkte der [Abo-Teilung](#abo-teilung) zählen in denselben Fenstern mit. `Retry-After` nennt die Zeit bis zum Ende des Fensters, bei Einladungen also bis zu einer Stunde. Die Tokens für Kommandos von `/v1/sync` verbrauchen sie nicht. Die Zähler liegen im Speicher der Instanz.

Störungen der Datenbank beantwortet an allen Endpunkten des Teilens `DatabaseDisturbanceFilter` mit 503 ([Anzeigename](#anzeigename)).

## Abo-Teilung

Einladungen in die Abo-Teilung eines Zahlers, Anfragen und Freigabe eines Beitritts, Entfernen, Austritt, „Mit der Familie teilen“ (eine Liste allen Personen der Abo-Teilung anbieten) und der eigene Stand ([#286](https://github.com/Murmli/MurmliV2/issues/286)); Tabellen, Zahler und Aufräumen beschreibt [billing.md](billing.md#abo-teilung). Die Endpunkte liegen in `Murmli.Backend.Api/SharedSubscriptions` (`SharedSubscriptionEndpoints`). Zeiten sind Unix-Millisekunden, Konto-IDs stehen in keiner Anfrage und keiner Antwort.

| Methode und Pfad | Antwort | Rate-Limit |
| --- | --- | --- |
| `GET /v1/shared-subscription` | 200 `{"role":"none","payerName":null,"mayInvite":false,"joins":[{"joinId":"…","payerName":"Anna","state":"waiting"}],"offers":[],"serverTime":1764414000000}`: der eigene Stand; ein Eintrag in `offers` ist `{"scopeId":"…","kind":"shoppingList","label":"Einkaufsliste","senderName":"Anna","isDeclined":false,"expiresAt":1764417600000}` | übrige Vorgänge |
| `GET /v1/shared-subscription/overview` | 200 `{"invitations":[{"invitationId":"…","expiresAt":1764417600000}],"joins":[{"joinId":"…","name":"Ben"}],"members":[{"memberId":"…","name":"Clara","usagePercent":25}],"ownUsagePercent":65,"formerMembersUsagePercent":10,"serverTime":1764414000000}`: die gültigen Einladungen und die wartenden Beitritte, je nach ihrem Ablauf, die Mitglieder ohne den Zahler nach ihrem Namen und die Anteile am Verbrauch, nur für den Zahler, ohne Einladungen, Beitritte und Mitglieder vor der ersten Einladung | übrige Vorgänge |
| `POST /v1/shared-subscription/invitations` | 200 `{"invitationId":"…","link":"https://dev.murmli.de/family#<Geheimnis>","expiresAt":1764417600000}`; ältere Einladungen bleiben gültig | Einladungen |
| `DELETE /v1/shared-subscription/invitations/{invitationId}` | 204, auch für eine schon zurückgezogene, abgelaufene, unbekannte oder fremde Einladung, an der sich dann nichts ändert | übrige Vorgänge |
| `POST /v1/shared-subscription/invitations/preview` mit `{"secret":"<Geheimnis>"}` | 200 `{"payerName":"Anna","state":"none"}`: der aktuelle Anzeigename des Zahlers als Name der Abo-Teilung und der Stand des Kontos in ihr. Die Vorschau ändert nichts und meldet schon jeden Ausgang, an dem ein Beitritt scheitern würde | Vorschau und Beitritt |
| `POST /v1/shared-subscription/joins` mit `{"secret":"<Geheimnis>","consent":true}` und Vorgangs-ID | 200 mit dem eigenen Stand: Der Beitritt wartet auf den Zahler, Mitglied ist das Konto damit noch nicht. Gehört es schon dazu oder wartet es schon, ändert sich nichts | Vorschau und Beitritt |
| `POST /v1/shared-subscription/joins/{joinId}/withdraw` mit Vorgangs-ID | 204: Die wartende Person zieht ihren Beitritt zurück | übrige Vorgänge |
| `POST /v1/shared-subscription/joins/{joinId}/approve` mit Vorgangs-ID | 204: Der Zahler gibt einen wartenden Beitritt frei, erst damit ist das Konto Mitglied | übrige Vorgänge |
| `POST /v1/shared-subscription/joins/{joinId}/decline` mit Vorgangs-ID | 204: Der Zahler lehnt einen wartenden Beitritt ab | übrige Vorgänge |
| `DELETE /v1/shared-subscription/members/{memberId}` mit Vorgangs-ID | 204: Der Zahler entfernt ein Mitglied, mit `?removeFromLists=true` auch aus allen geteilten Bereichen, die ihm selbst gehören | übrige Vorgänge |
| `POST /v1/shared-subscription/leave` mit Vorgangs-ID | 204: Das Konto tritt aus. Tritt der Zahler aus, löst das die Abo-Teilung für alle auf | übrige Vorgänge |
| `PUT /v1/scopes/{scopeId}/shared-subscription-offer` mit Vorgangs-ID | 200 `{"recipients":[{"memberId":"…","name":"Ben"}]}`: Der Besitzer bietet einen geteilten Bereich (eine Liste) allen Personen seiner Abo-Teilung an, die ihm noch nicht angehören. Ein neues Angebot ersetzt das alte samt den Antworten darauf | übrige Vorgänge |
| `POST /v1/scopes/{scopeId}/shared-subscription-offer/accept` mit Vorgangs-ID | 204: Das Konto nimmt das Angebot an und tritt dem Bereich bei, der dann mit dem nächsten Abgleich kommt. Gehört es ihm schon an, ändert sich nichts | übrige Vorgänge |
| `POST /v1/scopes/{scopeId}/shared-subscription-offer/decline` mit Vorgangs-ID | 204: Das Konto lehnt das Angebot ab | übrige Vorgänge |

- `role` ist `none`, `member` oder `payer` und gilt für die eigene Abo-Teilung. `state` der Vorschau gilt nur für die der Einladung und kann dazu `waiting` sein. Ohne Abo-Teilung ist `payerName` im eigenen Stand `null`.
- `mayInvite` sagt, ob das Konto jetzt einladen kann. Die App kann das nicht selbst entscheiden, weil sie nicht weiß, welches Produkt teilbar ist: Vor der ersten Einladung ist es bei `role` `none` schon `true`, bei einem Zahler ohne aktives teilbares Abo und bei einem [gesperrten Konto](authentication.md#konto-sperren) ist es `false`.
- `joins` im eigenen Stand sind die eigenen Beitritte, das zuletzt endende zuerst, höchstens einer je Abo-Teilung: `waiting`, `approved`, `declined`, `expired` oder `withdrawn`. Einen beendeten nennt der Stand, bis das Aufräumen ihn entfernt ([billing.md](billing.md#abo-teilung)), einen freigegebenen nur, solange die Mitgliedschaft daraus besteht. `payerName` ist dort der aktuelle Anzeigename des Zahlers und `null`, wenn es die Abo-Teilung nicht mehr gibt; ein wartender Beitritt ist dann `expired`. Unbekannte Werte von `state` muss die App vertragen.
- Eine Freigabe prüft noch einmal, ob das Konto beitreten kann. Scheitert sie daran, wartet der Beitritt weiter, und der Zahler kann ihn mit einer neuen Vorgangs-ID erneut freigeben. So auch, wenn das wartende Konto [gesperrt](authentication.md#konto-sperren) ist: Der Zahler erfährt das nicht, er bekommt 404 `shared-subscription-join-not-open`.
- `usagePercent`, `ownUsagePercent` und `formerMembersUsagePercent` sind die Anteile an den Credits, die im laufenden Zeitraum des Abos verbraucht sind ([billing.md](billing.md#abo-teilung)): je Mitglied, für den Zahler selbst und zusammen für alle, die nicht mehr dazugehören, auch mit gelöschtem Konto. Es sind ganze Prozent von 0 bis 100, jeder Anteil für sich kaufmännisch gerundet, die Summe kann deshalb von 100 abweichen. Ohne Verbrauch und nach dem Ende eines Zeitraums, bis der Store die Verlängerung meldet, sind alle 0. Eine Menge nennt die Antwort nicht.
- Ein Mitglied sieht von seiner Abo-Teilung nur den Zahler, die übrigen Mitglieder nennt nur die Übersicht. Mitglieds-IDs gelten je Mitgliedschaft: Wer wieder beitritt, bekommt eine neue.
- Entfernen und Austritt beenden keine Einladung: Mit einem noch gültigen Link kann die Person wieder anfragen. Listen ändern sich weder dadurch noch durch eine Auflösung, außer beim Entfernen mit `removeFromLists=true`: Dann verliert die Person die Listen des Zahlers, so als hätte er sie aus jeder einzeln entfernt ([Teilen](#teilen)), also enden dort auch alle offenen Einladungen. Listen anderer Personen und ihre eigenen behält sie.
- Wer zu der Abo-Teilung einer Einladung schon gehört oder dort wartet, bekommt in Vorschau und Beitritt seinen Stand, auch wenn sie abgelaufen oder zurückgezogen ist, bis das Aufräumen sie entfernt.
- Ein wartender Beitritt hängt nicht an seiner Einladung: Ihr Ablauf oder Zurückziehen ändert an ihm nichts.
- `offers` im eigenen Stand sind die Bereiche, die dem Konto angeboten sind, das zuerst ablaufende zuerst: Art und Name des Bereichs wie in der Vorschau beim [Teilen](#teilen), der aktuelle Anzeigename dessen, der ihn anbietet, und ob das Konto abgelehnt hat. Ein Angebot gilt so lange wie eine Einladung in die Abo-Teilung. Ein abgelehntes steht bis zu seinem Ablauf dort, ein angenommenes und eines für einen Bereich, dem das Konto schon angehört, nicht. Unbekannte Werte von `kind` muss die App vertragen.
- `recipients` nennt nach ihrem Namen, wem der Bereich angeboten ist, aber nur einem Konto, das jetzt auch die Übersicht sehen darf: Sonst ist es `null`, also für ein Mitglied und ebenso für einen Zahler ohne aktives teilbares Abo (`mayInvite` ist `false`). Angeboten ist der Bereich trotzdem. Eine Wiederholung nennt die Personen von jetzt.
- Anbieten kann auch ein Mitglied, der Zahler ist dann einer der Empfänger. Wer der Abo-Teilung erst später beitritt, bekommt ein älteres Angebot nicht.
- Ein Angebot verschwindet, wenn der Bereich gelöscht wird, sein Besitz wechselt oder sein Besitzer das Teilen beendet, wenn die Abo-Teilung endet, wenn eine der beiden Personen sie verlässt oder wenn der Besitzer den Empfänger aus dem Bereich entfernt. Wer den Bereich schon hat, behält ihn.

Jeder Handler prüft in dieser Reihenfolge:

1. Konto aus dem `AccountFeature`: Fehlt es oder hat die Löschung des Kontos begonnen, 410 `account-gone`.
2. Nur bei den Vorgängen an einem Beitritt und an einem Angebot, beim Entfernen und beim Austritt: Der Header `Murmli-Operation-Id` muss wie beim [Teilen](#teilen) eine UUID der Version 4 sein, sonst 400 `invalid-request`.
3. Rate-Limit über `SharingRateLimiter`, in denselben Fenstern wie das [Teilen](#teilen), sonst 429 `rate-limited`.
4. Nur bei Vorschau und Beitritt: Fehlt der Body oder `secret`, 400 `invalid-request`; ist beim Beitritt `consent` nicht `true`, 400 `consent-missing`; ist `secret` kein lesbares Geheimnis (`InvitationLinks.TryHash`), 404 `invitation-not-found`.
5. Abo-Teilung (`SharedSubscriptionReader`, `SharedSubscriptionInvitations`, `SharedSubscriptionMembership`, `SharedSubscriptionOffers`); `SharedSubscriptionProblems.FromRejection` übersetzt ihre Ablehnung. Ist das Konto nicht der Zahler, 403 `not-shared-subscription-payer` (Übersicht, Einladen, Zurückziehen einer Einladung, Freigeben, Ablehnen, Entfernen). Ist die Einladung unbekannt, zurückgezogen oder schon entfernt oder hat der Zahler gerade kein aktives teilbares Abo, 404 `invitation-not-found`; abgelaufen 410 `invitation-expired`. Kann das Konto nicht beitreten, 409 mit einem eigenen Problem-Typ je Ausgang: `account-refund-locked`, `already-in-shared-subscription`, `payer-cannot-join` oder `shared-subscription-full`; welcher gilt, wenn mehrere zutreffen, regelt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23). Ist das eigene Konto [gesperrt](authentication.md#konto-sperren), 403 `account-locked` (Vorschau, Beitritt, Einladen, Freigeben und Annehmen eines Angebots). Ist ein Beitritt unbekannt oder nicht mehr offen, gehört er beim Zurückziehen einem anderen Konto oder beim Freigeben und Ablehnen zu einer anderen Abo-Teilung oder ist beim Freigeben das wartende Konto gesperrt oder hat seine Löschung begonnen, 404 `shared-subscription-join-not-open`. Gibt es das Mitglied beim Entfernen in der eigenen Abo-Teilung nicht oder nicht mehr, 404 `member-not-found`; gehört das Konto beim Austritt oder Anbieten zu keiner Abo-Teilung, 409 `not-in-shared-subscription`. Beim Anbieten gelten außerdem die Ablehnungen des Einladens beim [Teilen](#teilen): 404 `scope-not-found`, 403 `not-scope-owner` und 403 `account-may-not-share`. Hat das Konto kein offenes Angebot für den Bereich (keines, abgelaufen, beantwortet oder verschwunden), ist das beim Annehmen und Ablehnen 404 `shared-subscription-offer-not-open`; verhindert eine Grenze die Annahme, 409 `membership-limit-reached` oder `scope-full` wie beim Beitritt über eine Einladung, und das Angebot bleibt offen. Beginnt die Löschung des Kontos während des Einladens, Beitretens oder Annehmens, 410 `account-gone`.

Die Vorgänge an einem Beitritt und an einem Angebot, das Entfernen und der Austritt speichern ihr Ergebnis unter der Vorgangs-ID wie die Vorgänge des [Teilens](#teilen), mit denselben Regeln für die App: Eine Wiederholung legt nie einen zweiten Beitritt an, auch nicht nach dem Zurückziehen oder nachdem die Einladung entfernt ist, beendet nie eine Mitgliedschaft, die erst danach entstanden ist, und beantwortet nie ein neueres Angebot. Sie bekommt denselben Ausgang, der Body einer 200 zeigt aber den Stand von jetzt. Dieselbe ID für einen anderen Vorgang, einen anderen Beitritt, ein anderes Mitglied oder einen anderen Bereich ist 400 `invalid-request`. Bricht das Entfernen mit `removeFromLists=true` ab, etwa mit 503, kann die Person schon einige Listen verloren haben, gehört aber noch zur Abo-Teilung: Dieselbe Anfrage noch einmal erledigt den Rest.

Link, Geheimnis und Hash entstehen wie beim [Teilen](#teilen) mit `InvitationLinks`, der Link hat aber den Pfad `/family`: `https://<Host>/family#<Geheimnis>`. Daran erkennen App und Website, wohin er führt; Zuordnung zur App und Seite dafür bauen [#288](https://github.com/Murmli/MurmliV2/issues/288) und [#289](https://github.com/Murmli/MurmliV2/issues/289). Störungen der Datenbank beantwortet `DatabaseDisturbanceFilter` mit 503 ([Anzeigename](#anzeigename)).

## Credits

Zwei Endpunkte für die App ([#278](https://github.com/Murmli/MurmliV2/issues/278)): `GET /v1/credits` liefert den Kontostand, aus dem das Konto bezahlt, das Kontingent des laufenden Abo-Zeitraums ([#282](https://github.com/Murmli/MurmliV2/issues/282)) und die Preise der Aktionen, die Credits kosten, `GET /v1/credits/bookings` den Verlauf der Buchungen dieses Kontostands. Die Handler liegen in `Murmli.Backend.Api/Credits` (`CreditEndpoints`), die Regeln dahinter stehen in [billing.md](billing.md#kontostand). Zeiten sind Unix-Millisekunden, Konto-IDs stehen in keiner Antwort. Alle Werte hier sind erfunden.

`GET /v1/credits`:

```json
{
  "balance": 5,
  "origin": "own",
  "lots": [{ "remaining": 5, "expiresAt": 1767225600000 }],
  "period": { "quota": 8, "endsAt": 1767225600000 },
  "prices": [{ "actionKind": "refineShoppingListItem", "price": 3 }]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `balance` | Zahl | Kontostand, auch 0 oder darunter, immer die Summe von `lots[].remaining` |
| `origin` | Text | wessen Kontostand es ist, `own` (der eigene) oder `payer` (der des Zahlers der [Abo-Teilung](#abo-teilung), in der das Konto Mitglied ist); der Zahler selbst sieht `own` |
| `lots` | Liste | Chargen, die jetzt zählen und einen Rest ungleich 0 haben, in der Reihenfolge, in der Abbuchungen sie nutzen: früheste Verfallsdaten zuerst, Chargen ohne zuletzt; leer ohne Credits |
| `lots[].remaining` | Zahl | Rest der Charge, auch unter 0 |
| `lots[].expiresAt` | Zahl oder `null` | Verfallsdatum, ab genau diesem Zeitpunkt zählt die Charge nicht mehr |
| `period` | Objekt oder `null` | der laufende bezahlte Zeitraum eines Abos, der zuerst endet, solange sein [Kontingent](billing.md#kontingent) zählt |
| `period.quota` | Zahl | Kontingent, das der Zeitraum gebracht hat, die volle Menge; was davon übrig ist, steht in `lots` |
| `period.endsAt` | Zahl | Ende des Zeitraums, ab dem das Kontingent verfallen ist |
| `prices` | Liste | ein Eintrag je Art einer Aktion |
| `prices[].actionKind` | Text | feste Kennung der Art: `refineShoppingListItem` (Bereinigen eines rohen Eintrags der Einkaufsliste) |
| `prices[].price` | Zahl | Preis über 0, den eine Abbuchung jetzt nähme |

`GET /v1/credits/bookings`, ab der zweiten Seite mit `?cursor=<nextCursor>`:

```json
{
  "bookings": [
    { "kind": "expiry", "cause": "date", "actionKind": null, "amount": -8, "bookedAt": 1764633600000 },
    { "kind": "reversal", "cause": null, "actionKind": "refineShoppingListItem", "amount": 3, "bookedAt": 1764417660000 },
    { "kind": "debit", "cause": null, "actionKind": "refineShoppingListItem", "amount": -3, "bookedAt": 1764417600000 },
    { "kind": "quota", "cause": null, "actionKind": null, "amount": 8, "bookedAt": 1764331260000 }
  ],
  "nextCursor": null
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `bookings` | Liste | höchstens 50 Buchungen, die neuesten zuerst; leer ohne Buchungen |
| `bookings[].kind` | Text | Art: `startingCredits` (Startguthaben), `quota` (Kontingent), `debit` (Abbuchung), `reversal` (Rückbuchung), `correction` ([Korrektur](billing.md#korrekturen) im Admin-Bereich, eine Gutschrift oder ein Abzug) oder `expiry` (Verfall) |
| `bookings[].cause` | Text oder `null` | nur beim Verfall sein Anlass: `date` (Verfallsdatum), `subscription` (im Zusammenhang mit einem Abo oder einer Abo-Teilung, nach den Regeln aus [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23)) oder `storeRefund` (Erstattung durch den Store) |
| `bookings[].actionKind` | Text oder `null` | nur bei Abbuchung und Rückbuchung die Art der Aktion, dieselbe Kennung wie in `prices` |
| `bookings[].amount` | Zahl, nie 0 | Änderung des Kontostands, das Vorzeichen ist die Richtung; auch ein Verfall kann ihn heben, wenn eine Charge mit einem Rest unter 0 verfällt |
| `bookings[].bookedAt` | Zahl | Zeitpunkt der Buchung, beim Verfall nach Datum das Verfallsdatum und nicht der Zeitpunkt der Anfrage, die ihn festhält |
| `nextCursor` | Text oder `null` | Cursor der nächsten, älteren Seite, `null` auf der letzten |

Jeder Handler prüft in dieser Reihenfolge:

1. Konto aus dem `AccountFeature`: Fehlt es oder hat die Löschung des Kontos begonnen, 410 `account-gone`.
2. Nur beim Verlauf: Ist `cursor` angegeben, aber nicht lesbar (auch leer oder mehrfach), 400 `invalid-request`. Die App beginnt dann wieder mit der ersten Seite.

- Der Stand gilt zum Beginn der Anfrage nach dem `TimeProvider`. Ist ein Verfall fällig, buchen ihn beide Endpunkte, bevor sie lesen ([billing.md](billing.md#verfall)), so passen Kontostand und Verlauf in jeder Reihenfolge der Aufrufe zusammen: Ein `GET` schreibt hier also absichtlich. Wird die Sperre des Kontostands dafür nicht rechtzeitig frei (`Billing:LockTimeout`), kommt die 503 von `DatabaseDisturbanceFilter` statt einer Antwort ohne den Verfall, und die nächste Anfrage holt ihn nach.
- Ein Mitglied einer [Abo-Teilung](#abo-teilung) sieht in `GET /v1/credits` Kontostand, Chargen und Zeitraum des Zahlers, nach dem Ende der Mitgliedschaft mit der nächsten Anfrage wieder den eigenen Kontostand. Wer der Zahler ist, sagt keiner der beiden Endpunkte, sein Name steht im eigenen Stand der Abo-Teilung.
- Der Verlauf zeigt die Buchungen desselben Kontostands, die Aufträge darin aber nur dem, der sie ausgelöst hat ([billing.md](billing.md#lesen-für-die-app)):

  | Buchung auf dem Kontostand | Zahler | Mitglied, das den Auftrag ausgelöst hat | übrige Mitglieder |
  | --- | --- | --- | --- |
  | Startguthaben, Kontingent, Korrektur, Verfall | ja | ja | ja |
  | Abbuchung und Rückbuchung des Zahlers | ja | – | nein |
  | Abbuchung und Rückbuchung eines Mitglieds | nein | ja | nein |

- Warum und von wem eine Korrektur stammt, sagt keiner der beiden Endpunkte ([billing.md](billing.md#korrekturen)).
- Wechselt der Zahler zwischen zwei Seiten, geht der Verlauf ab derselben Stelle auf dem neuen Kontostand weiter, ohne Fehler.
- `period` ist `null` ohne laufenden bezahlten Zeitraum, also ohne Abo, nach dem Ende eines Zeitraums, bis der Store die Verlängerung meldet (auch im Zahlungsaufschub), und nach einer Erstattung, außerdem, wenn der Zeitraum kein [Kontingent](billing.md#kontingent) gebracht hat, etwa bei einem Produkt ohne Wert. Ob das Konto ein Abo hat, sagt das Feld deshalb nicht. Ist das Kontingent aufgebraucht, bleibt `period` stehen, obwohl seine Charge in `lots` fehlt.
- Die Preise stammen aus denselben Einstellungen wie die Abbuchung ([billing.md](billing.md#lesen-für-die-app)). Ein geänderter Preis gilt auf jeder Instanz spätestens nach `Billing:SettingsCacheDuration`, ohne Neustart und ohne Update der App.
- Die Seiten folgen dem Zeitpunkt der Buchung, bei Gleichstand ihrer Id. Der Cursor ist die Stelle der letzten gezeigten Buchung (Zeitpunkt und Id als Base64url, `CreditBookingCursor`), die nächste Seite beginnt direkt danach. Neue Buchungen stehen am Anfang und verschieben keine spätere Seite, die App sieht sie nach einem neuen Laden. Dasselbe gilt für eine Buchung mit früherem Zeitpunkt, die erst nach dem Laden ihrer Stelle gespeichert wurde (eine Rückbuchung nimmt ihren Zeitpunkt, bevor sie auf die Sperre wartet). Die Reihenfolge innerhalb einer Millisekunde ist beliebig, aber auf jeder Seite dieselbe.
- Beide Antworten kommen allein aus den eigenen Daten, ohne Aufruf eines anderen Dienstes. Ein Rate-Limit gibt es deshalb nicht, wie bei `GET /v1/users/me`.
- Für die App gilt:
  - Unbekannte Felder ignoriert sie, und einen unbekannten Wert von `origin`, `kind`, `cause` oder `actionKind` zeigt sie mit einem allgemeinen Text.
  - Den Cursor reicht sie nur weiter, ohne ihn zu deuten. Er läuft nie ab.
  - Sie berechnet den Kontostand nie aus dem Verlauf, beide müssen nicht aufgehen: Zwischen zwei Anfragen kann eine Buchung liegen, und in einer Abo-Teilung fehlen im Verlauf die Aufträge der anderen.
  - Nach dem ersten Live-Gang kommen nur neue Felder und neue Werte hinzu.

## Abo

Zwei Endpunkte ([#281](https://github.com/Murmli/MurmliV2/issues/281)) halten den [Abo-Stand](billing.md#abo-stand) aktuell, einer für die App und einer für RevenueCat. Die Handler liegen in `Murmli.Backend.Api/Subscriptions` (`SubscriptionEndpoints`). Für ein einzelnes Konto fragt außerdem der [Admin-Bereich](#abo-eines-kontos) RevenueCat ab.

### Kauf melden

`POST /v1/users/me/purchases` ruft die App nach einem Kauf und nach einer Wiederherstellung auf, ohne Body: Das Backend fragt selbst bei RevenueCat nach und übernimmt nichts, was die App behauptet. Der neue Stand und seine Buchungen sind gespeichert, wenn die 200 ankommt:

```json
{ "subscriptionChanged": true }
```

`subscriptionChanged` ist `false`, wenn sich am Abo-Stand nichts geändert hat: Er war schon bekannt, oder RevenueCat zeigt den Kauf noch nicht. Der Handler prüft in dieser Reihenfolge:

1. Konto aus dem `AccountFeature`: Fehlt es oder hat die Löschung des Kontos begonnen, 410 `account-gone`, ebenso, wenn sie während der Anfrage beginnt.
2. Rate-Limit über `PurchaseReportRateLimiter` (Singleton, festes Fenster je Konto wie bei den anderen, [Teilen](#teilen)), sonst 429 `rate-limited`: `PurchaseReports:PerAccountPerMinute` Meldungen je Minute (Standard 10, 1 bis 1.000.000).
3. `SubscriptionRefresher.RefreshAsync`: Erreicht das Backend RevenueCat nicht oder lehnt RevenueCat ab, 502 `store-unavailable`, der gespeicherte Stand bleibt. Dasselbe gilt, wenn wegen verschiedener Uhren zweier Instanzen offen ist, ob die Antwort neuer ist als der gespeicherte Stand ([billing.md](billing.md#stand)). Die Abfrage läuft auch weiter, wenn die Verbindung abbricht, denn die App kann direkt nach dem Kauf geschlossen werden.

Jede Meldung lässt sich wiederholen, ohne etwas doppelt zu buchen.

### Ereignisse von RevenueCat

`POST /v1/revenuecat/events` ist der Webhook, an den RevenueCat Ereignisse zustellt, der einzige anonyme Endpunkt unter `/v1`. Ihn schützen zwei Prüfungen, die beide bestehen müssen:

- Der Header `Authorization` gleicht genau `RevenueCat:WebhookAuthorization`.
- Der Header `X-RevenueCat-Webhook-Signature` (`t=<Zeit>,v1=<Signatur>`) trägt die Signatur des Bodys: HMAC-SHA256 über `<Zeit>.<roher Body>` in Hex mit `RevenueCat:WebhookSigningSecret` als Schlüssel, als Text und nicht aus Hex gelesen.

`RevenueCatWebhook` rechnet immer beide und vergleicht in konstanter Zeit, eine 401 sagt nicht, welche scheiterte. Das Alter der Signatur prüft er nicht, ein wiederholtes Ereignis wirkt ohnehin nur einmal.

| Status | Wann |
| --- | --- |
| 200 | beide Prüfungen bestanden und das Ereignis gespeichert, auch ein unlesbares oder schon bekanntes; verarbeitet wird es danach im Hintergrund ([billing.md](billing.md#ereignisse)) |
| 401 | Prüfung nicht bestanden, nichts gespeichert |
| 413 | Body über 256 KB (`SubscriptionEndpoints.MaximumEventBytes`) |
| 503 | Störung der Datenbank, RevenueCat stellt erneut zu |

Ein Rate-Limit hat er nicht: Alle Ereignisse kommen von RevenueCat, eine abgewiesene Zustellung käme nur später noch einmal, und ohne beide Geheimnisse schreibt niemand in die Datenbank.

## Abgleich

`POST /v1/sync` ([sync.md](sync.md)). Den Body liest der Endpunkt selbst, ohne Parameter-Binding, damit die Prüfungen in der Reihenfolge aus [sync.md](sync.md#fehler-der-ganzen-anfrage) laufen: Konto aus dem `AccountFeature` (fehlt es oder hat die Löschung des Kontos begonnen, 410), fehlender `Content-Type` (415), `Murmli-Device-Id` (400), Anfragen je Gerät und je Konto (429), Body mit einer Kopie von `JsonSerializerOptions.Web` mit `NumberHandling = JsonNumberHandling.Strict`, damit eine Zahl in einem String als falscher Typ gilt, und `PropertyNameCaseInsensitive = false`, damit ein Feld nur mit exaktem Namen zählt und etwa `DataTypes` als unbekanntes Feld wegfällt (über `Sync:MaxRequestBytes` 413, kein JSON oder falscher Rahmen 400), Zahl der Kommandos (413), Kommandos je Konto (429, nur bei Anfragen mit Kommandos). Einen vorhandenen `Content-Type`, der kein JSON ist, beantwortet schon das Routing mit 415 ohne Body (Metadaten von `Accepts<SyncRequest>`). Die Grenze für den Body setzt `RequestSizeLimitAttribute` als Metadaten des Endpunkts aus `Sync:MaxRequestBytes`, Kestrel bricht das Lesen darüber mit 413 ab. Kommandos bleiben `JsonElement`, der Kern prüft jedes einzeln. Die Verarbeitung bekommt ein mit `RequestAborted` verknüpftes Token mit der Frist `Sync:RequestDeadline` (45 s, Echtzeit); läuft sie ab, antwortet der Endpunkt mit 503. `Accept-Encoding` liest der Endpunkt mit `StringWithQualityHeaderValue.TryParseStrictList` (`Microsoft.Net.Http.Headers`) und gibt dem Kern als `SyncResponseEncoding` mit, ob das Gerät gzip annimmt. Die Antwort schreibt der Kern in einen Puffer, komprimiert nach [sync.md](sync.md#kompression), und nennt ihre Kodierung im Ergebnis; `SyncResponseResult` sendet ihn mit `Content-Type: application/json; charset=utf-8`, `Vary: Accept-Encoding`, `Content-Length` und bei gzip `Content-Encoding: gzip`. Jede Anfrage, die der Endpunkt selbst abweist (410, 415 ohne `Content-Type`, 400, 413, 429, 503), zählt er über `ApiTelemetry` in `murmli.sync.requests.rejected` mit dem Grund ([telemetry.md](telemetry.md#abgleich)).

Die Rate-Limits hält `SyncRateLimiter` (Singleton in `Murmli.Backend.Api/Sync`) in vier `PartitionedRateLimiter` aus `System.Threading.RateLimiting`: je ein festes Fenster von einer Minute je Konto und Gerät (`Sync:RateLimits:DeviceRequestsPerMinute`) und je Konto (`Sync:RateLimits:AccountRequestsPerMinute`), für Kommandos ein Token Bucket je Konto mit `Sync:RateLimits:AccountCommandsPerHour` Tokens, den die Partition laufend um ein Sechzigstel davon je Minute auffüllt, abgerundet und mindestens um eins, und für den Verbindungsaufbau des Live-Kanals ein festes Fenster von einer Minute je Konto und Gerät (`Sync:RateLimits:LiveConnectsPerDevicePerMinute`, [Live-Kanal](#live-kanal)). Der Endpunkt nimmt Erlaubnisse nur per `AttemptAcquire`, ohne Warteschlange, und gibt sie nie zurück, auch wenn eine spätere Prüfung scheitert. Scheitert eine Erlaubnis, antwortet er mit `RateLimitedProblem`: 429 und `Retry-After` in ganzen Sekunden aus `MetadataName.RetryAfter` der Lease, aufgerundet und mindestens 1. Die Zähler liegen im Speicher der Instanz.

## Live-Kanal

`GET /v1/sync/live` ([sync.md](sync.md#live-kanal)) in `Murmli.Backend.Api/Live` (`LiveEndpoints`). Der Handler prüft in dieser Reihenfolge:

1. Konto aus dem `AccountFeature`: Fehlt es oder hat die Löschung des Kontos begonnen, 410 `account-gone`.
2. Der Header `Murmli-Device-Id` muss eine UUID der Version 4 im Format `D` sein, sonst 400 `invalid-request`. Die Geräte-ID steht danach als `DeviceId` am Request-Span.
3. Verbindungsaufbau je Konto und Gerät über `SyncRateLimiter` (`Sync:RateLimits:LiveConnectsPerDevicePerMinute`, festes Fenster von einer Minute, Schlüssel als String wie bei `/v1/sync`), sonst 429 `rate-limited` per `RateLimitedProblem`.
4. Anmelden in `LiveConnectionRegistry`: Hat das Konto schon `Sync:Live:MaxConnectionsPerAccount` Verbindungen anderer Geräte, 429 `rate-limited` per `RateLimitedProblem` mit `Sync:Live:ConnectionLimitRetryAfter`.

Danach schreibt `LiveStreamResult` den Strom: Status 200, `Content-Type: text/event-stream`, `Cache-Control: no-cache,no-store`, `Pragma: no-cache` und `Content-Encoding: identity`, damit keine Zwischenstation puffert oder komprimiert; Puffern der Antwort aus (`DisableBuffering`), Antwort sofort begonnen und nach jedem Rahmen geleert. Der Endpunkt hat keinen `DatabaseDisturbanceFilter`, weil er selbst nicht auf die Datenbank zugreift (das Konto liest `UserTelemetryMiddleware`), und keine `http.server`-Metriken (`DisableHttpMetrics`), weil seine Dauer die Verteilung aller Anfragen verzerrte ([telemetry.md](telemetry.md#live-kanal)). Jede Abweisung des Handlers zählt der Endpunkt in `murmli.sync.live.connections.rejected`, jede Verbindung in `murmli.sync.live.connections.opened` und `murmli.sync.live.connections.ended`.

## Admin-Bereich

Alles, was der [Admin-Bereich](admin.md) außer der Konto-ID von der API braucht, liegt unter `/v1/admin` ([#324](https://github.com/Murmli/MurmliV2/issues/324)). Zugang hat nur ein Konto mit der Rolle `admin`, wer sie wie bekommt, steht in [authentication.md](authentication.md#zugang-zum-admin-bereich).

| Methode und Pfad | Antwort |
| --- | --- |
| `GET /v1/admin/access` | 204 ohne Body: Das Konto hat Zugang |
| `GET /v1/admin/settings` | 200 mit allen [Einstellungen](#einstellungen) zu Abo und Credits |
| `PUT /v1/admin/settings/{name}` | 200 mit der geänderten Einstellung |
| `GET /v1/admin/settings/{name}/changes` | 200 mit dem Protokoll der Einstellung |
| `GET /v1/admin/ai/usage` | 200 mit [Verbrauch und Kosten der KI](#verbrauch-der-ki) in einem Zeitraum |
| `GET /v1/admin/ai/prices` | 200 mit allen [Preisen der KI](#preise-der-ki) und ihrem Protokoll |
| `POST /v1/admin/ai/prices` | 200 mit dem angelegten Preis |
| `PUT /v1/admin/ai/prices/{priceId}` | 200 mit dem korrigierten Preis |
| `DELETE /v1/admin/ai/prices/{priceId}` | 204 ohne Body: Der Preis ist gelöscht |
| `GET /v1/admin/ai/models` | 200 mit den [Modellen der KI](#modelle-der-ki) je Aktion und ihrem Protokoll |
| `PUT /v1/admin/ai/models/{actionKind}` | 200 mit dem getesteten und eingetragenen Modell |
| `GET /v1/admin/ai/keys` | 200 mit den [Schlüsseln der KI](#schlüssel-der-ki) und ihrem Protokoll |
| `POST /v1/admin/ai/keys` | 200 mit dem getesteten und angelegten Schlüssel |
| `PUT /v1/admin/ai/keys/{keyId}/position` | 204 ohne Body: Der Schlüssel steht an der neuen Stelle |
| `DELETE /v1/admin/ai/keys/{keyId}` | 204 ohne Body: Der Schlüssel ist entfernt |
| `GET /v1/admin/ai/pause` | 200 mit der Angabe, ob die [KI für alle Konten pausiert](#pause-der-ki) ist, und dem Protokoll |
| `POST /v1/admin/ai/pause-changes` | 200 mit der Pause und ihrem Protokoll nach der Änderung |
| `GET /v1/admin/app/minimum-versions` | 200 mit der [Mindestversion der App](#mindestversionen-festlegen) je Plattform und ihrem Protokoll |
| `PUT /v1/admin/app/minimum-versions/{platform}` | 200 mit allen Mindestversionen und ihren Protokollen nach der Änderung |
| `POST /v1/admin/accounts/search` | 200 mit den [Konten](#korrekturen-von-credits), auf die ein Anzeigename oder eine Konto-ID passt |
| `POST /v1/admin/accounts/credit-bookings` | 200 mit einer Seite der [Buchungen eines Kontos](#buchungen-eines-kontos) |
| `POST /v1/admin/accounts/credit-corrections` | 200 mit dem Konto nach der Korrektur |
| `POST /v1/admin/accounts/subscriptions` | 200 mit den gespeicherten [Abos eines Kontos](#abo-eines-kontos) |
| `POST /v1/admin/accounts/subscription-refreshes` | 200 mit den Abos eines Kontos nach einer neuen Abfrage bei RevenueCat |
| `GET /v1/admin/accounts/admins` | 200 mit allen Konten, die die [Rolle `admin`](#rolle-admin) haben |
| `POST /v1/admin/accounts/admin-role` | 200 mit der Angabe, ob ein Konto die Rolle hat, und ihrem Protokoll |
| `POST /v1/admin/accounts/admin-role-changes` | 200 mit der Rolle und ihrem Protokoll nach der Änderung |
| `GET /v1/admin/accounts/ai-locked` | 200 mit allen Konten, deren [KI gesperrt](#sperre-der-ki) ist |
| `POST /v1/admin/accounts/ai-lock` | 200 mit der Angabe, ob die KI eines Kontos gesperrt ist, und dem Protokoll |
| `POST /v1/admin/accounts/ai-lock-changes` | 200 mit der Sperre und ihrem Protokoll nach der Änderung |
| `GET /v1/admin/accounts/locked` | 200 mit allen [gesperrten Konten](#sperre-eines-kontos) |
| `POST /v1/admin/accounts/lock` | 200 mit der Angabe, ob ein Konto gesperrt ist, und dem Protokoll |
| `POST /v1/admin/accounts/lock-changes` | 200 mit der Sperre und ihrem Protokoll nach der Änderung |
| `POST /v1/admin/accounts/ai-usage` | 200 mit der Zahl der [Aufträge an die KI](#ki-nutzung-eines-kontos), die ein Konto in einem Zeitraum ausgelöst hat |
| `POST /v1/admin/change-log` | 200 mit einer Seite des [gemeinsamen Protokolls](#gemeinsames-protokoll) aller Änderungen |
| `GET /v1/admin/change-log/authors` | 200 mit den Konten, von denen es darin Einträge gibt |

- Der Admin-Bereich fragt `GET /v1/admin/access` erst nach `GET /v1/users/me`: Das legt ein fehlendes Konto an und liefert die Konto-ID, die 403 nennt sie nicht.
- `AdminAccessMiddleware` ([Pipeline](#pipeline)) prüft den Pfad ohne Rücksicht auf Groß- und Kleinschreibung und vor dem Endpunkt. Ohne Anmeldung antwortet alles unter `/v1/admin` mit 401, ohne Zugang mit 403 `admin-access-missing`, auch ein unbekannter Pfad, eine falsche Methode oder ein kaputter Body. Erst mit Zugang kommen 404, 405 und 400. Nur eine Anfrage, die eine zu alte App nennt, endet schon vorher ([Mindestversion der App](#mindestversion-der-app)).
- Ob das Konto die Rolle `admin` hat (`identity.users.roles`), liest `UserTelemetryMiddleware` bei jeder Anfrage neu. Ein Entzug wirkt deshalb mit der nächsten Anfrage, auch wenn das JWT noch gilt.
- 403 bekommt auch, wer kein Konto hat oder dessen Löschung begonnen hat, nie 410 `account-gone`. Die Handler prüfen deshalb weder Konto noch Zugang selbst; nur eine Änderung der [Rolle `admin`](#rolle-admin) sieht unter ihrer Sperre noch einmal nach, ob das ändernde Konto die Rolle noch hat. 410 antworten nur die Änderungen an [Einstellungen](#einstellungen), [Preisen](#preise-der-ki), [Modellen](#modelle-der-ki) und [Schlüsseln der KI](#schlüssel-der-ki), an der [Pause der KI](#pause-der-ki), an den [Mindestversionen der App](#mindestversionen-festlegen), an der Rolle, an der [Sperre der KI](#sperre-der-ki) und an der [Sperre eines Kontos](#sperre-eines-kontos), wenn das Konto währenddessen gelöscht wird, sowie [Korrektur](#korrekturen-von-credits), [Buchungen](#buchungen-eines-kontos), [Abo](#abo-eines-kontos), Rolle, Sperren und [KI-Nutzung](#ki-nutzung-eines-kontos) eines Kontos, wenn es das eigene ist und währenddessen gelöscht wird.
- Neue Endpunkte kommen in `UseApi` in die Gruppe `adminEndpoints`, eine Untergruppe von `databaseEndpoints` ([Anzeigename](#anzeigename)). Der Schutz hängt am Pfad und gilt für sie ohne weiteres Zutun. Eine fremde Konto-ID oder ein Suchbegriff steht dort nie in Pfad oder Query ([Entscheidungen](#entscheidungen)).

### Einstellungen

Die Einstellungen zu Abo und Credits ([#325](https://github.com/Murmli/MurmliV2/issues/325)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AdminSettingEndpoints`), was für eine Änderung und ihr Protokoll gilt, steht in [billing.md](billing.md#einen-wert-ändern). Zeiten sind Unix-Millisekunden, Konto-IDs stehen in keiner Antwort. Die gespeicherten Werte in den Beispielen sind erfunden.

`GET /v1/admin/settings`:

```json
{
  "appliesWithinSeconds": 60,
  "settings": [
    {
      "name": "RenewalTolerance",
      "kind": "duration",
      "minimum": "00:00:00",
      "maximum": "7.00:00:00",
      "value": "00:41:00",
      "storedValue": "41 Minuten",
      "isValid": false
    }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `appliesWithinSeconds` | Zahl | nach so vielen Sekunden gilt eine Änderung spätestens überall, aufgerundet aus `Billing:SettingsCacheDuration` |
| `settings` | Liste | jede Einstellung mit einem Standard, auch die [je Produkt](billing.md#einstellungen-je-produkt); ein Eintrag der Tabelle ohne Standard fehlt |
| `settings[].kind` | Text | Art des Werts: `integer`, `duration` oder `boolean` |
| `settings[].minimum`, `settings[].maximum` | Text | erlaubter Bereich, beide Grenzen eingeschlossen |
| `settings[].value` | Text | der Wert, der nach dem Stand der Tabelle gilt; ohne gültigen Eintrag der Standard |
| `settings[].storedValue` | Text oder `null` | der gespeicherte Text, auch ein ungültiger; `null`, wenn der Eintrag fehlt |
| `settings[].isValid` | Boolean | `false`, wenn statt des Eintrags der Standard gilt |

Alle Werte sind Text in der Schreibweise der Tabelle ([billing.md](billing.md#einstellungen)), auch Zahlen und `true` oder `false`. Gelesen wird die Tabelle selbst, nicht der Stand, den die Instanz gerade nutzt: Eine eben gemachte Änderung steht sofort in der Antwort, auch wenn sie noch nicht überall gilt.

`PUT /v1/admin/settings/{name}` bekommt den neuen Wert und als `expectedValue` den `storedValue`, den die Person gesehen hat:

```json
{ "value": "01:17:00", "expectedValue": "41 Minuten" }
```

Der Handler prüft in dieser Reihenfolge:

1. Fehlt der Body oder `value`, 400 `invalid-request`. Kaputtes JSON und eine Zahl statt eines Texts bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Gibt es keine Einstellung mit genau diesem Namen, auch bei anderer Groß- und Kleinschreibung, 404 `setting-not-found`.
3. Hat der Wert die falsche Art oder liegt er außerhalb des Bereichs, 400 `setting-value-invalid`.
4. Ist etwas anderes gespeichert als `expectedValue`, 409 `setting-changed`. Das gilt auch, wenn der neue Wert schon gespeichert ist, und wenn die andere Änderung erst während des Speicherns kommt. Fehlt `expectedValue`, zählt das wie `null`: Die Person hat keinen Eintrag gesehen.

- Jede Ablehnung lässt Wert und Protokoll unverändert und nennt weder einen Wert noch den erlaubten Bereich, der steht in der Liste.
- Ist der neue Wert schon gespeichert, antwortet der Endpunkt mit 200, ohne zu schreiben.
- Eine Vorgangs-ID gibt es nicht: Ging nur die Antwort verloren, bekommt die Wiederholung 409, und das Protokoll zeigt die eigene Änderung.

`GET /v1/admin/settings/{name}/changes`:

```json
{
  "changes": [{ "oldValue": "41 Minuten", "newValue": "01:17:00", "changedAt": 1767225600000, "changedBy": "Murmli 4711" }]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `changes` | Liste | alle Einträge des [Protokolls](billing.md#protokoll) zu dieser Einstellung, die neuesten zuerst; leer ohne Änderung |
| `changes[].oldValue` | Text oder `null` | vorher gespeicherter Text; `null`, wenn der Eintrag fehlte |
| `changes[].newValue` | Text | neuer Wert |
| `changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos; `null`, wenn es gelöscht ist |

Für einen unbekannten Namen antwortet auch dieser Endpunkt mit 404 `setting-not-found`.

### Verbrauch der KI

Die Antworten des KI-Anbieters, ihre Tokens ([#326](https://github.com/Murmli/MurmliV2/issues/326)) und ihre Kosten ([#327](https://github.com/Murmli/MurmliV2/issues/327)) als Summen über einen Zeitraum. Der Handler liegt in `Murmli.Backend.Api/Admin` (`AiUsageEndpoints`), was zählt und was fehlt, steht in [ai.md](ai.md#auswertung). Konten und Aufträge stehen nie in der Antwort, die [KI-Nutzung eines Kontos](#ki-nutzung-eines-kontos) hat einen eigenen Endpunkt. Die Werte im Beispiel sind erfunden.

`GET /v1/admin/ai/usage?from=2026-02-10&to=2026-02-11`:

```json
{
  "from": "2026-02-10",
  "to": "2026-02-11",
  "total": { "answers": 3, "inputTokens": 1300, "outputTokens": 70, "cost": 0.208008, "isCostComplete": true },
  "days": [
    {
      "day": "2026-02-10",
      "sum": { "answers": 3, "inputTokens": 1300, "outputTokens": 70, "cost": 0.208008, "isCostComplete": true },
      "groups": [
        {
          "model": "example-model",
          "actionKind": "refineShoppingListItem",
          "sum": { "answers": 3, "inputTokens": 1300, "outputTokens": 70, "cost": 0.208008, "isCostComplete": true }
        }
      ]
    },
    {
      "day": "2026-02-11",
      "sum": { "answers": 0, "inputTokens": 0, "outputTokens": 0, "cost": 0, "isCostComplete": true },
      "groups": []
    }
  ],
  "groups": [
    {
      "model": "example-model",
      "actionKind": "refineShoppingListItem",
      "sum": { "answers": 3, "inputTokens": 1300, "outputTokens": 70, "cost": 0.208008, "isCostComplete": true }
    }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `from`, `to` | Text | erster und letzter Tag des Zeitraums, beide eingeschlossen |
| `total` | Objekt | Summe über den ganzen Zeitraum |
| `days` | Liste | jeder Tag des Zeitraums, der früheste zuerst; ohne Verbrauch mit Nullen und leeren `groups` |
| `days[].groups`, `groups` | Liste | Summen je Modell und Aktionsart, für den Tag bzw. den ganzen Zeitraum, sortiert nach Modell, dann nach Aktionsart |
| `model` | Text | Kennung des Modells, das geantwortet hat |
| `actionKind` | Text | Kennung der Aktionsart ([Credits](#credits)), auch eine, die nur eine neuere Version kennt |
| `answers`, `inputTokens`, `outputTokens` | Zahl | Zahl der Antworten, Input- und Output-Tokens |
| `cost` | Zahl oder `null` | Kosten in US-Dollar, ungerundet und nur der Antworten, die einen [Preis](ai.md#preise-und-kosten) haben; `null`, wenn es Antworten gibt, aber keine einen hat |
| `isCostComplete` | Boolean | `false`, wenn einer Antwort der Preis fehlt |

- Tage sind Kalendertage nach deutscher Zeit, in Anfrage und Antwort als `yyyy-MM-dd` statt als Unix-Millisekunden.
- Ohne `from` und `to` gelten die letzten 30 Tage samt heute. Welche das sind, sagt die Antwort.
- 400 `invalid-request`, wenn nur einer der beiden Tage angegeben ist, `to` vor `from` liegt, der Zeitraum mehr als 366 Tage umfasst (beide Enden mitgezählt, so passt auch ein Schaltjahr) oder am 31.12.9999 endet, denn danach gibt es keinen Tag mehr, bis zu dessen Beginn die Abfrage liest. Ein unlesbares Datum bekommt vorher die 400 des Frameworks ohne Problem-Typ.
- Ein Zeitraum in der Zukunft ist erlaubt und liefert Nullen.

### Preise der KI

Die Preise der Modelle, aus denen der [Verbrauch der KI](#verbrauch-der-ki) seine Kosten rechnet ([#327](https://github.com/Murmli/MurmliV2/issues/327)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AiModelPriceEndpoints`), was ein Preis bewirkt und was im Protokoll steht, beschreibt [ai.md](ai.md#preise-und-kosten). Beträge sind US-Dollar je Million Tokens, Tage `yyyy-MM-dd`, Zeitpunkte Unix-Millisekunden. Konto-IDs stehen in keiner Antwort. Modelle und Beträge in den Beispielen sind erfunden.

`GET /v1/admin/ai/prices`:

```json
{
  "prices": [
    {
      "id": "0b6f2c1e-6a53-4f0e-9d0a-3c1f5a7e2b94",
      "model": "example-model",
      "state": { "validFrom": "2026-02-01", "inputPerMillionTokens": 123.45, "outputPerMillionTokens": 678.9 }
    }
  ],
  "changes": [
    {
      "model": "example-model",
      "oldState": null,
      "newState": { "validFrom": "2026-02-01", "inputPerMillionTokens": 123.45, "outputPerMillionTokens": 678.9 },
      "changedAt": 1767225600000,
      "changedBy": "Murmli 4711"
    }
  ],
  "answeredModels": ["example-model", "other-model"],
  "configuredModels": ["example-model"]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `prices` | Liste | alle Preise, sortiert nach Modell, je Modell der neueste Tag zuerst |
| `model` | Text | Kennung des Modells, mit der der Anbieter antwortet |
| `validFrom` | Text | erster Tag nach deutscher Zeit, an dem der Preis gilt |
| `inputPerMillionTokens`, `outputPerMillionTokens` | Zahl | Beträge für Input- und Output-Tokens |
| `changes` | Liste | das ganze Protokoll, auch zu gelöschten Preisen, die neuesten Änderungen zuerst |
| `changes[].oldState`, `changes[].newState` | Objekt oder `null` | Stand vor und nach der Änderung; `oldState` ist `null`, wenn sie den Preis angelegt, `newState`, wenn sie ihn gelöscht hat |
| `changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos; `null`, wenn es gelöscht ist |
| `answeredModels` | Liste | jedes Modell, das schon geantwortet hat, auch ohne Preis, sortiert |
| `configuredModels` | Liste | jedes Modell, das für eine Aktion [eingetragen](#modelle-der-ki) ist, auch wenn es noch nicht geantwortet hat, einmal und sortiert |

`POST /v1/admin/ai/prices` legt einen Preis an:

```json
{
  "model": "example-model",
  "state": { "validFrom": "2026-02-01", "inputPerMillionTokens": 123.45, "outputPerMillionTokens": 678.9 }
}
```

`PUT /v1/admin/ai/prices/{priceId}` korrigiert Tag und Beträge, nie das Modell. `expectedState` ist der Stand, den die Person gesehen hat:

```json
{
  "state": { "validFrom": "2026-02-03", "inputPerMillionTokens": 135.79, "outputPerMillionTokens": 678.9 },
  "expectedState": { "validFrom": "2026-02-01", "inputPerMillionTokens": 123.45, "outputPerMillionTokens": 678.9 }
}
```

`DELETE /v1/admin/ai/prices/{priceId}` bekommt nur `expectedState`, ebenfalls im Body. `POST` und `PUT` antworten mit dem Preis in der Form von `prices[]`.

Geprüft wird in dieser Reihenfolge:

1. 400 `invalid-request`, wenn der Body oder eines seiner Felder fehlt, das Modell leer ist, mehr als 200 Zeichen hat (ohne Leerzeichen am Rand gezählt und gespeichert) oder das Zeichen U+0000 enthält, oder wenn ein Betrag negativ ist, über 999.999,999999 liegt oder mehr als sechs Nachkommastellen hat. Es zählen die geschriebenen Nachkommastellen, auch Nullen am Ende (`1.2500000`). Für `expectedState` gilt dasselbe. Kaputtes JSON, ein Betrag als Text, ein unlesbares Datum und eine `priceId`, die keine UUID ist, bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. `PUT` und `DELETE`: Gibt es den Preis nicht, 404 `ai-model-price-not-found`.
3. `PUT` und `DELETE`: Ist ein anderer Stand gespeichert als `expectedState`, 409 `ai-model-price-changed`. Das gilt auch, wenn der neue Stand schon gespeichert ist, und wenn jemand den Preis erst während des Speicherns ändert oder löscht.
4. `POST` und `PUT`: Hat das Modell ab diesem Tag schon einen anderen Preis, 409 `ai-model-price-exists`.

- Jede Ablehnung lässt Preise und Protokoll unverändert und nennt keinen Wert.
- Sind `state` und `expectedState` gleich dem gespeicherten Stand, antwortet `PUT` mit 200, ohne zu schreiben.
- Eine Vorgangs-ID gibt es nicht: Ging nur die Antwort verloren, bekommt die Wiederholung 409, beim Löschen 404, und das Protokoll zeigt die eigene Änderung.
- Welcher Tag heute ist, sagt die Liste nicht. Der Admin-Bereich nimmt dafür `to` aus `GET /v1/admin/ai/usage` ohne Zeitraum.

### Modelle der KI

Das Modell jeder Aktion der KI ([#384](https://github.com/Murmli/MurmliV2/issues/384)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AiModelEndpoints`), was eine Änderung bewirkt, was der Test prüft und was im Protokoll steht, beschreibt [ai.md](ai.md#modell-wechseln). Zeitpunkte sind Unix-Millisekunden. Konto-IDs stehen in keiner Antwort. Die Modelle in den Beispielen sind erfunden.

`GET /v1/admin/ai/models`:

```json
{
  "appliesWithinSeconds": 120,
  "models": [
    {
      "actionKind": "refineShoppingListItem",
      "model": { "provider": "anthropic", "model": "example-model" }
    }
  ],
  "changes": [
    {
      "actionKind": "refineShoppingListItem",
      "oldModel": null,
      "newModel": { "provider": "anthropic", "model": "example-model" },
      "changedAt": 1767225600000,
      "changedBy": "Murmli 4711"
    }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `appliesWithinSeconds` | Zahl | nach so vielen Sekunden gilt eine Änderung spätestens überall |
| `models` | Liste | jede Aktion, die diese Version kennt |
| `actionKind` | Text | Kennung der Aktion, dieselbe wie im [Verbrauch der KI](#verbrauch-der-ki) |
| `models[].model` | Objekt oder `null` | Modell der Aktion; `null`, wenn keines eingetragen ist |
| `provider` | Text | Kennung des Anbieters, derzeit nur `anthropic` |
| `changes` | Liste | das ganze Protokoll, auch zu Aktionen, die nur eine andere Version kennt, die neuesten Änderungen zuerst |
| `changes[].oldModel`, `changes[].newModel` | Objekt | Modell vor und nach der Änderung; `oldModel` ist `null`, wenn die Aktion keines hatte |
| `changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos; `null`, wenn es gelöscht ist |

`PUT /v1/admin/ai/models/{actionKind}` testet ein Modell beim Anbieter und trägt es ein. `expectedModel` ist das Modell, das die Person gesehen hat, `null` oder weggelassen für keines. Die Antwort hat die Form von `models[]`:

```json
{
  "model": { "provider": "anthropic", "model": "other-model" },
  "expectedModel": { "provider": "anthropic", "model": "example-model" }
}
```

Geprüft wird in dieser Reihenfolge:

1. 400 `invalid-request`, wenn der Body, `model` oder ein Feld von `model` oder `expectedModel` fehlt, der Anbieter in `model` unbekannt ist oder die Kennung leer ist, mehr als 200 Zeichen hat (ohne Leerzeichen am Rand gezählt und gespeichert), U+0000 oder `sk-ant-` enthält, dieses ohne Rücksicht auf Groß- und Kleinschreibung. Kaputtes JSON und ein Wert vom falschen Typ bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Gibt es die Aktion nicht, 404 `ai-action-not-found`.
3. Hat die Aktion ein anderes Modell als `expectedModel`, 409 `ai-model-changed`. Das gilt auch, wenn die andere Änderung erst während des Tests oder des Speicherns kommt.
4. Lehnt der Test das Modell ab, 400 `ai-model-not-accepted` mit dem Feld `reason`. Hat er kein Ergebnis, 502 `ai-provider-unavailable`. Er dauert höchstens 60 Sekunden.

| `reason` | Bedeutung |
| --- | --- |
| `unknownModel` | der Anbieter kennt das Modell nicht |
| `forbidden` | dem Schlüssel fehlen Rechte für dieses Modell |
| `requestRejected` | der Anbieter lehnt die Anfrage der Aktion mit diesem Modell ab |
| `outputTruncated` | die Antwort war zu lang und wurde abgeschnitten |
| `answerUnusable` | die Antwort war nicht brauchbar |
| `noUsableKey` | es gibt keinen nutzbaren [Schlüssel](#schlüssel-der-ki) |

- Jede Ablehnung lässt Modell und Protokoll unverändert und nennt weder das Modell noch die Meldung des Anbieters.
- Ist `model` schon eingetragen und zugleich `expectedModel`, antwortet `PUT` mit 200, ohne zu testen und zu schreiben.
- Eine Vorgangs-ID gibt es nicht: Ging nur die Antwort verloren, bekommt die Wiederholung 409, und das Protokoll zeigt die eigene Änderung.

### Schlüssel der KI

Die Schlüssel, mit denen das Backend den KI-Anbieter aufruft ([#383](https://github.com/Murmli/MurmliV2/issues/383)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AiKeyEndpoints`), was eine Änderung bewirkt und was im Protokoll steht, beschreibt [ai.md](ai.md#schlüssel-ändern). Zeitpunkte sind Unix-Millisekunden. Ein ganzer Schlüssel und Konto-IDs stehen in keiner Antwort. Namen und Zeichen in den Beispielen sind erfunden.

`GET /v1/admin/ai/keys`:

```json
{
  "appliesWithinSeconds": 120,
  "keys": [
    {
      "id": "5f0d3c1a-8a53-4f0e-9d0a-3c1f5a7e2b94",
      "provider": "anthropic",
      "name": "Erster",
      "lastCharacters": "ab12",
      "isReadable": true
    }
  ],
  "changes": [
    {
      "provider": "anthropic",
      "name": "Erster",
      "lastCharacters": "ab12",
      "oldPosition": null,
      "newPosition": 1,
      "changedAt": 1767225600000,
      "changedBy": "Murmli 4711"
    }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `appliesWithinSeconds` | Zahl | nach so vielen Sekunden gilt eine Änderung spätestens überall |
| `keys` | Liste | alle Schlüssel, sortiert nach Anbieter, je Anbieter in der Reihenfolge der Nutzung |
| `provider` | Text | Kennung des Anbieters, derzeit nur `anthropic` |
| `lastCharacters` | Text | die letzten vier Zeichen, bei einem kürzeren Startwert weniger, nie der ganze Schlüssel |
| `keys[].isReadable` | Boolean | `false`, wenn das jetzige Zertifikat ihn nicht entschlüsselt: Das Backend überspringt ihn |
| `changes` | Liste | das ganze Protokoll, auch zu entfernten Schlüsseln, die neuesten Änderungen zuerst |
| `changes[].oldPosition`, `changes[].newPosition` | Zahl oder `null` | Stelle vor und nach der Änderung, ab 1; `oldPosition` ist `null`, wenn sie den Schlüssel angelegt, `newPosition`, wenn sie ihn entfernt hat |
| `changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos; `null`, wenn es gelöscht ist |

`POST /v1/admin/ai/keys` testet einen Schlüssel beim Anbieter und hängt ihn hinten an. Die Antwort hat die Form von `keys[]`:

```json
{
  "provider": "anthropic",
  "name": "Zweiter",
  "key": "example-key-not-a-real-one",
  "expectedKeyIds": ["5f0d3c1a-8a53-4f0e-9d0a-3c1f5a7e2b94"]
}
```

`PUT /v1/admin/ai/keys/{keyId}/position` verschiebt einen Schlüssel, die übrigen rücken nach:

```json
{ "position": 1, "expectedKeyIds": ["5f0d3c1a-8a53-4f0e-9d0a-3c1f5a7e2b94", "c27be1d4-1f6e-4b8a-a3c5-90e6d2f7184b"] }
```

`DELETE /v1/admin/ai/keys/{keyId}` bekommt nur `expectedKeyIds`, ebenfalls im Body. `expectedKeyIds` nennt immer alle Schlüssel des Anbieters in der Reihenfolge, die die Person gesehen hat.

Geprüft wird in dieser Reihenfolge:

1. 400 `invalid-request`, wenn der Body oder eines seiner Felder fehlt, der Anbieter unbekannt ist, der Schlüssel nicht aus 20 bis 500 druckbaren ASCII-Zeichen ohne Leerzeichen, Komma und doppelte Anführungszeichen besteht oder `position` nicht zwischen 1 und der Zahl der `expectedKeyIds` liegt. Ebenso, wenn der Name leer ist, mehr als 100 Zeichen hat (ohne Leerzeichen am Rand gezählt und gespeichert), U+0000, den Schlüssel selbst oder `sk-ant-` enthält, beides ohne Rücksicht auf Groß- und Kleinschreibung. Kaputtes JSON, eine Zahl als Text und eine Id, die keine UUID ist, bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Sind andere Schlüssel oder eine andere Reihenfolge gespeichert als `expectedKeyIds` oder gibt es `keyId` nicht, 409 `ai-keys-changed`. Das gilt auch, wenn die andere Änderung erst während des Tests oder des Speicherns kommt. Eine 404 gibt es nicht.
3. `POST`: Lehnt der Anbieter den Schlüssel im Test ab, 400 `ai-key-not-accepted` mit dem Feld `reason`. Hat der Test kein Ergebnis, 502 `ai-provider-unavailable`. Er dauert höchstens 15 Sekunden.

| `reason` | Bedeutung |
| --- | --- |
| `invalid` | der Anbieter kennt den Schlüssel nicht, oder er ist gesperrt oder abgelaufen |
| `forbidden` | dem Schlüssel fehlen Rechte |
| `exhausted` | Guthaben oder Ausgabengrenze ist erschöpft |
| `other` | jeder andere Grund |

- Jede Ablehnung lässt Schlüssel und Protokoll unverändert und nennt weder Schlüssel noch Name noch die Meldung des Anbieters.
- Steht der Schlüssel schon an `position`, antwortet `PUT` mit 204, ohne zu schreiben.
- Eine Vorgangs-ID gibt es nicht: Ging nur die Antwort verloren, bekommt die Wiederholung 409, und das Protokoll zeigt die eigene Änderung.
- Denselben Schlüssel zweimal anzulegen ist erlaubt, vergleichen ließe er sich nur entschlüsselt.

### Pause der KI

Freigeschaltete Konten sehen, ob die KI für alle Konten pausiert ist, pausieren sie und starten sie wieder ([#493](https://github.com/Murmli/MurmliV2/issues/493)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AiPauseEndpoints`), was die Pause bewirkt, steht in [ai.md](ai.md#ki-pausieren). Zeiten sind Unix-Millisekunden, Konto-IDs stehen in keiner Antwort, die Begründung im Beispiel ist erfunden.

`GET /v1/admin/ai/pause`:

```json
{
  "isPaused": true,
  "appliesWithinSeconds": 5,
  "changes": [
    { "isPaused": true, "reason": "Erfundene Begründung", "changedAt": 1767312000000, "changedBy": "Murmli 4711" }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `isPaused` | Boolean | `true`, wenn die KI für alle Konten pausiert ist |
| `appliesWithinSeconds` | Zahl | nach so vielen Sekunden gilt eine Änderung spätestens überall |
| `changes` | Liste | das ganze Protokoll, die neuesten Änderungen zuerst; leer, solange niemand die KI pausiert hat |
| `changes[].isPaused` | Boolean | `true`, wenn die KI pausiert, `false`, wenn sie wieder gestartet wurde |
| `changes[].reason` | Text | Begründung der Änderung |
| `changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos, das geändert hat; `null`, wenn es gelöscht ist |

`POST /v1/admin/ai/pause-changes` pausiert die KI mit `{"isPaused":true,"reason":"Erfundene Begründung"}` und startet sie mit `false`, auch dann mit einer Begründung. Die Antwort hat dieselbe Form und zeigt den Stand nach der Änderung. Geprüft wird in dieser Reihenfolge, jede Ablehnung ändert nichts:

1. 400 `invalid-request`, wenn der Body oder eines seiner Felder fehlt oder wenn `reason` ohne Leerzeichen am Rand leer ist, mehr als 200 Zeichen hat oder das Zeichen U+0000 enthält. Kaputtes JSON und ein Wert vom falschen Typ bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Wurde das eigene Konto seit Beginn der Anfrage gelöscht oder hat seine Löschung begonnen, 410 `account-gone`.
3. Ist die KI schon pausiert oder läuft sie schon wieder, 409 `ai-pause-changed`. Das gilt auch, wenn die andere Änderung erst während des Speicherns kommt.

- Eine Vorgangs-ID gibt es nicht ([Entscheidungen](#entscheidungen)): Ging nur die Antwort verloren, bekommt die Wiederholung 409, und das Protokoll zeigt die eigene Änderung.
- Begründung und Konto stehen nur in diesen beiden Antworten und im [gemeinsamen Protokoll](#gemeinsames-protokoll). Die App erfährt über den [Kontostatus](sync.md#kontostatus) nur, dass die KI pausiert ist.

### Mindestversionen festlegen

Freigeschaltete Konten sehen die [Mindestversion der App](#mindestversion-der-app) je Plattform, legen sie fest, ändern sie und entfernen sie wieder ([#512](https://github.com/Murmli/MurmliV2/issues/512)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`MinimumAppVersionEndpoints`). Zeiten sind Unix-Millisekunden, Konto-IDs stehen in keiner Antwort, Version und Begründung im Beispiel sind erfunden.

`GET /v1/admin/app/minimum-versions`:

```json
{
  "appliesWithinSeconds": 60,
  "platforms": [
    { "platform": "android", "minimumVersion": null, "changes": [] },
    {
      "platform": "ios",
      "minimumVersion": "1.4.0",
      "changes": [
        { "oldVersion": null, "newVersion": "1.4.0", "reason": "Erfundene Begründung", "changedAt": 1767312000000, "changedBy": "Murmli 4711" }
      ]
    }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `appliesWithinSeconds` | Zahl | nach so vielen Sekunden gilt eine Änderung spätestens überall, solange die Datenbank antwortet |
| `platforms` | Liste | jede Plattform, nach ihrer Kennung geordnet |
| `platforms[].platform` | Text | `android` oder `ios` |
| `platforms[].minimumVersion` | Text oder `null` | älteste Version, die noch unterstützt wird, wie gespeichert, also auch ein Wert in falscher Form; `null` ohne Mindestversion |
| `platforms[].changes` | Liste | das ganze Protokoll der Plattform, die neuesten Änderungen zuerst; leer, solange niemand etwas festgelegt hat |
| `platforms[].changes[].oldVersion`, `newVersion` | Text oder `null` | Mindestversion vor und nach der Änderung; `null` ohne Mindestversion |
| `platforms[].changes[].reason` | Text | Begründung der Änderung |
| `platforms[].changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `platforms[].changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos, das geändert hat; `null`, wenn es gelöscht ist |

`PUT /v1/admin/app/minimum-versions/{platform}` ändert die Mindestversion einer Plattform mit `{"minimumVersion":"1.5.0","expectedMinimumVersion":"1.4.0","reason":"Erfundene Begründung"}`. `expectedMinimumVersion` ist die Mindestversion, die die Person gesehen hat, `null` steht in beiden Feldern für keine: `null` in `minimumVersion` entfernt sie. Die Antwort hat dieselbe Form und zeigt den Stand nach der Änderung. Geprüft wird in dieser Reihenfolge, jede Ablehnung ändert nichts:

1. Kaputtes JSON, ein Wert vom falschen Typ und ein Body, dem eines der beiden Felder mit einer Version fehlt, bekommen die 400 des Frameworks ohne Problem-Typ.
2. 400 `invalid-request`, wenn der Body fehlt, es die Plattform nicht gibt (Groß- und Kleinschreibung zählt nicht), `minimumVersion` keine Version in der Form aus [Mindestversion der App](#mindestversion-der-app) ist, beide Versionen gleich sind oder `reason` fehlt, ohne Leerzeichen am Rand leer ist, mehr als 200 Zeichen hat oder das Zeichen U+0000 enthält.
3. Wurde das eigene Konto seit Beginn der Anfrage gelöscht oder hat seine Löschung begonnen, 410 `account-gone`.
4. Gespeichert ist etwas anderes als `expectedMinimumVersion`, 409 `minimum-app-version-changed`. Das gilt auch, wenn die andere Änderung erst während des Speicherns kommt.

- Eine Vorgangs-ID gibt es nicht ([Entscheidungen](#entscheidungen)): Ging nur die Antwort verloren, bekommt die Wiederholung 409, und das Protokoll zeigt die eigene Änderung.
- Begründung und Konto stehen nur in diesen beiden Antworten und im [gemeinsamen Protokoll](#gemeinsames-protokoll).

### Korrekturen von Credits

Kontosuche und Korrekturen am Kontostand eines Kontos ([#328](https://github.com/Murmli/MurmliV2/issues/328)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AdminAccountEndpoints`), was eine Korrektur bewirkt, beschreibt [billing.md](billing.md#korrekturen), die Regeln dazu stehen in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23). Zeiten sind Unix-Millisekunden, Konten, Mengen und Begründungen in den Beispielen erfunden.

Beide Endpunkte sind `POST`, auch die Suche, die nur liest: Suchbegriff und Konto-ID stehen so nur im Body ([Entscheidungen](#entscheidungen)). Konto-IDs anderer nennt die API nur hier, beim [Abo](#abo-eines-kontos) und bei den [Buchungen eines Kontos](#buchungen-eines-kontos), in den Listen der Konten mit der [Rolle `admin`](#rolle-admin), mit [gesperrter KI](#sperre-der-ki) und der [gesperrten Konten](#sperre-eines-kontos) und im [gemeinsamen Protokoll](#gemeinsames-protokoll), dort für das betroffene Konto und in der Auswahl der Personen, denn ein Anzeigename ist nicht eindeutig.

`POST /v1/admin/accounts/search` sucht Konten, etwa mit `{"term":"Erika"}`:

```json
{
  "accounts": [
    {
      "accountId": "3f1c9a52-6d0e-4b7a-8c21-5e9d7f4a1b60",
      "displayName": "Erika Beispiel",
      "createdAt": 1767225600000,
      "balance": 37,
      "isPaidByOther": false,
      "isRefundLocked": false,
      "isLocked": false
    }
  ],
  "hasMore": false
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `accounts` | Liste | höchstens 25 Konten: zuerst die, deren ganzer Anzeigename der Begriff ist, dann nach Anzeigename, Anlage und Konto-ID; ohne Treffer leer |
| `accounts[].displayName` | Text oder `null` | Anzeigename; `null` bei einem Konto, das noch keinen hat |
| `accounts[].createdAt` | Zahl | Zeitpunkt, zu dem das Konto entstanden ist |
| `accounts[].balance` | Zahl | der eigene Kontostand, auch unter 0, nie der eines Zahlers |
| `accounts[].isPaidByOther` | Boolean | `true`, solange in einer [Abo-Teilung](#abo-teilung) ein anderes Konto bezahlt; der eigene Kontostand [ruht](billing.md#aufträge) dann |
| `accounts[].isRefundLocked` | Boolean | `true`, wenn das Konto nach einer Erstattung gesperrt ist |
| `accounts[].isLocked` | Boolean | `true`, wenn das Konto [von Hand gesperrt](#sperre-eines-kontos) ist |
| `hasMore` | Boolean | `true`, wenn es weitere Treffer gibt; blättern lässt sich nicht |

- Ist der Begriff eine UUID, sucht der Endpunkt nur das Konto mit dieser ID. Sonst sucht er ihn als Teil des Anzeigenamens, ohne Rücksicht auf Groß- und Kleinschreibung; `%` und `_` stehen für sich selbst.
- Konten, deren Löschung begonnen hat, fehlen.
- 400 `invalid-request`, wenn der Body oder `term` fehlt oder der Begriff ohne Leerzeichen am Rand leer ist, mehr als 40 Zeichen hat oder ein Zeichen enthält, das in keinem Anzeigenamen erlaubt ist.

`POST /v1/admin/accounts/credit-corrections` bucht eine Korrektur, mit einer Vorgangs-ID im Header `Murmli-Operation-Id`:

```json
{
  "accountId": "3f1c9a52-6d0e-4b7a-8c21-5e9d7f4a1b60",
  "amount": -4,
  "reason": "Erfundene Begründung"
}
```

Die Antwort ist das Konto nach der Buchung in der Form von `accounts[]`. Geprüft wird in dieser Reihenfolge:

1. 400 `invalid-request`, wenn die Vorgangs-ID fehlt oder keine UUID der Version 4 im Format `D` ist, der Body oder eines seiner Felder fehlt, `amount` 0 ist oder außerhalb von -1.000.000 bis 1.000.000 liegt oder `reason` ohne Leerzeichen am Rand leer ist, mehr als 200 Zeichen hat oder das Zeichen U+0000 enthält. Eine `accountId`, die keine UUID ist, eine Menge als Text oder mit Nachkommastellen und kaputtes JSON bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Gibt es das Konto nicht oder hat seine Löschung begonnen, 404 `account-not-found`, beim eigenen Konto 410 `account-gone`.
3. Ist der Vorgang für dieses Konto schon gebucht, 200 mit dem Konto von jetzt, ohne noch einmal zu buchen, auch bei anderer Menge oder Begründung.
4. Ist das Konto nach einer Erstattung gesperrt, 409 `credit-balance-locked`, auch bei einer Gutschrift.
5. Ist ein Abzug größer als der Kontostand, 409 `credit-balance-insufficient` mit dem Kontostand im Feld `balance`.

- Eine Ablehnung mit einem dieser Problem-Typen bucht nichts und merkt sich die Vorgangs-ID nicht. Nach ihr nimmt ein Client für den nächsten Versuch eine neue, ebenso für eine andere Korrektur: Eine schon gebuchte ID mit einer anderen Korrektur sähe wie ein Erfolg aus. Ohne Antwort und nach jeder anderen, neben einer 5xx auch 401, 408, 429 oder eine 400 ohne Problem-Typ, schickt er dieselbe Korrektur unter derselben ID noch einmal: Eine solche Antwort sagt nichts über einen früheren Versuch.
- Wird das Konto, das korrigiert, währenddessen gelöscht, ist die Korrektur an einem anderen Konto trotzdem gebucht, `authorDisplayName` ist in dessen [Buchungen](#buchungen-eines-kontos) dann `null`.
- Die App sieht eine Korrektur nur als Buchung der Art `correction`, ohne Begründung und ohne das Konto, das korrigiert hat ([Credits](#credits)).

### Abo eines Kontos

Die gespeicherten Abos eines einzelnen Kontos und eine neue Abfrage bei RevenueCat ([#514](https://github.com/Murmli/MurmliV2/issues/514)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AdminAccountSubscriptionEndpoints`), was der Abo-Stand bedeutet, beschreibt [billing.md](billing.md#abo-stand), die Regeln dazu stehen in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23). Zeiten sind Unix-Millisekunden, Konto und Produkt im Beispiel erfunden.

`POST /v1/admin/accounts/subscriptions` bekommt `{"accountId":"…"}` und antwortet mit dem Konto in der Form von `accounts[]` ([Korrekturen von Credits](#korrekturen-von-credits)) und allen Abos, die das Backend zu ihm gespeichert hat:

```json
{
  "account": {
    "accountId": "3f1c9a52-6d0e-4b7a-8c21-5e9d7f4a1b60",
    "displayName": "Erika Beispiel",
    "createdAt": 1767225600000,
    "balance": 37,
    "isPaidByOther": false,
    "isRefundLocked": false,
    "isLocked": false
  },
  "subscriptions": [
    {
      "productId": "prod0000000000",
      "status": "active",
      "periodStartsAt": 1767225600000,
      "periodEndsAt": 1769904000000,
      "paidPeriodStartsAt": 1767225600000,
      "paidPeriodEndsAt": 1769904000000,
      "refundedPeriodStartsAt": null,
      "isActive": true,
      "autoRenewalStatus": "will_renew",
      "isListed": true,
      "isSandbox": false,
      "fetchedAt": 1767312000000
    }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `subscriptions` | Liste | alle gespeicherten Abos des Kontos selbst, der neueste Zeitraum zuerst; leer ohne ein Abo. Das Abo, das ein anderes Konto mit ihm [teilt](#abo-teilung), fehlt |
| `subscriptions[].productId` | Text oder `null` | Id des Produkts bei RevenueCat |
| `subscriptions[].status` | Text oder `null` | Status bei RevenueCat, auch ein unbekannter; `null`, wenn `isListed` `false` ist |
| `subscriptions[].periodStartsAt`, `periodEndsAt` | Zahl, das Ende auch `null` | Zeitraum, den RevenueCat zuletzt gezeigt hat; `null` ohne bekanntes Ende |
| `subscriptions[].paidPeriodStartsAt`, `paidPeriodEndsAt` | Zahl oder `null` | letzter Zeitraum mit [bestätigter Zahlung](billing.md#stand); beide `null` ohne einen |
| `subscriptions[].refundedPeriodStartsAt` | Zahl oder `null` | Beginn des zuletzt erstatteten Zeitraums; `null` ohne Erstattung |
| `subscriptions[].isActive` | Boolean | ob das Abo jetzt aktiv ist, nach der [Auskunft](billing.md#auskunft), also auch noch während der `RenewalTolerance` nach seinem Ende |
| `subscriptions[].autoRenewalStatus` | Text oder `null` | ob sich das Abo verlängert, als Text von RevenueCat, auch ein unbekannter |
| `subscriptions[].isListed` | Boolean | `false`, wenn RevenueCat das Abo nicht mehr für dieses Konto führt; Produkt, Zeiträume und `autoRenewalStatus` sind dann die zuletzt bekannten |
| `subscriptions[].isSandbox` | Boolean | `true` bei einem Abo aus der Sandbox, es zählt wie ein echtes |
| `subscriptions[].fetchedAt` | Zahl | Beginn der letzten Abfrage bei RevenueCat, deren Antwort gespeichert ist |

`POST /v1/admin/accounts/subscription-refreshes` bekommt denselben Body, fragt aber zuerst RevenueCat nach allen Abos des Kontos, wie nach einem [gemeldeten Kauf](#kauf-melden). Der neue Stand und seine Buchungen sind gespeichert, wenn die 200 ankommt. Die Antwort hat dieselben Felder, gelesen nach der Abfrage, und dazu `subscriptionChanged`: `true`, wenn sich der gespeicherte Abo-Stand geändert hat. Verglichen wird mit der letzten gespeicherten Antwort von RevenueCat, gleich wer sie ausgelöst hat, nicht mit dem, was die Person zuvor gesehen hat. Auch bei `false` kann die Abfrage gebucht haben, etwa ein [Kontingent](billing.md#kontingent), dessen Einstellung bisher fehlte.

Beide prüfen in dieser Reihenfolge:

1. 400 `invalid-request`, wenn der Body oder `accountId` fehlt. Eine `accountId`, die keine UUID ist, und kaputtes JSON bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Gibt es das Konto nicht oder hat seine Löschung begonnen, 404 `account-not-found`, beim eigenen Konto 410 `account-gone`. Das Backend fragt RevenueCat dann gar nicht erst, und beginnt die Löschung während der Abfrage, speichert es nichts.
3. Nur bei der Abfrage 502 `store-unavailable`, in denselben Fällen wie beim [Melden eines Kaufs](#kauf-melden): Der gespeicherte Stand bleibt, und von selbst wiederholt das Backend die Abfrage nicht.

- Die Abfrage läuft auch weiter, wenn die Verbindung abbricht, damit gespeichert ist, was RevenueCat antwortet.
- Sie lässt sich wiederholen, ohne etwas doppelt zu buchen, und zählt nicht in das Rate-Limit, das für die Meldungen der Person gilt. Ein eigenes hat sie nicht ([Entscheidungen](#entscheidungen)).

### Buchungen eines Kontos

Alle Buchungen am eigenen Kontostand eines einzelnen Kontos ([#514](https://github.com/Murmli/MurmliV2/issues/514)). Der Handler liegt in `Murmli.Backend.Api/Admin` (`AdminAccountEndpoints`), was anders ist als im [Verlauf der App](#credits), beschreibt [billing.md](billing.md#lesen-für-den-admin-bereich). Zeiten sind Unix-Millisekunden, Konten, Mengen und Begründung im Beispiel erfunden.

`POST /v1/admin/accounts/credit-bookings` bekommt `{"accountId":"…","cursor":null}`, ab der zweiten Seite mit dem `nextCursor` der vorigen, und antwortet mit dem Konto in der Form von `accounts[]` ([Korrekturen von Credits](#korrekturen-von-credits)) und einer Seite seiner Buchungen:

```json
{
  "account": {
    "accountId": "3f1c9a52-6d0e-4b7a-8c21-5e9d7f4a1b60",
    "displayName": "Erika Beispiel",
    "createdAt": 1767225600000,
    "balance": 37,
    "isPaidByOther": false,
    "isRefundLocked": false,
    "isLocked": false
  },
  "bookings": [
    {
      "kind": "correction",
      "cause": null,
      "actionKind": null,
      "amount": -4,
      "bookedAt": 1767312000000,
      "isOrderedByOther": false,
      "reason": "Erfundene Begründung",
      "authorDisplayName": "Murmli 4711"
    },
    {
      "kind": "debit",
      "cause": null,
      "actionKind": "refineShoppingListItem",
      "amount": -3,
      "bookedAt": 1767268800000,
      "isOrderedByOther": true,
      "reason": null,
      "authorDisplayName": null
    },
    {
      "kind": "startingCredits",
      "cause": null,
      "actionKind": null,
      "amount": 44,
      "bookedAt": 1767225600000,
      "isOrderedByOther": false,
      "reason": null,
      "authorDisplayName": null
    }
  ],
  "nextCursor": null
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `bookings` | Liste | höchstens 50 Buchungen, die neuesten zuerst; leer ohne Buchungen |
| `bookings[].kind`, `cause`, `actionKind`, `amount`, `bookedAt` | wie im [Verlauf der App](#credits) | dieselben Werte wie dort, auch ein unbekannter kommt so, wie er gespeichert ist |
| `bookings[].isOrderedByOther` | Boolean | `true` bei einer Abbuchung oder Rückbuchung, deren Auftrag ein anderes Mitglied der [Abo-Teilung](#abo-teilung) ausgelöst hat, auch ein inzwischen gelöschtes; welches, nennt die API nie |
| `bookings[].reason` | Text oder `null` | nur bei einer Korrektur ihre Begründung |
| `bookings[].authorDisplayName` | Text oder `null` | nur bei einer Korrektur der aktuelle Anzeigename des Kontos, das korrigiert hat; auch dort `null`, wenn es gelöscht ist |
| `nextCursor` | Text oder `null` | Cursor der nächsten, älteren Seite, `null` auf der letzten |

Geprüft wird in dieser Reihenfolge:

1. 400 `invalid-request`, wenn der Body oder `accountId` fehlt oder `cursor` angegeben, aber nicht lesbar ist, auch leer. Eine `accountId`, die keine UUID ist, und kaputtes JSON bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Gibt es das Konto nicht oder hat seine Löschung begonnen, 404 `account-not-found`, beim eigenen Konto 410 `account-gone`.

- Ein fälliger Verfall ist gebucht, bevor der Endpunkt liest. Zusammen ergeben alle Seiten deshalb `account.balance`, solange zwischen den Anfragen nichts gebucht wird.
- Reihenfolge und Cursor sind dieselben wie im [Verlauf der App](#credits): Neue Buchungen verschieben keine spätere Seite und erscheinen erst nach einem neuen Laden.

### Rolle `admin`

Freigeschaltete Konten sehen, wer die Rolle `admin` und damit Zugang hat, und geben oder nehmen sie anderen ([#487](https://github.com/Murmli/MurmliV2/issues/487)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AdminRoleEndpoints`), was für eine Änderung und ihr Protokoll gilt, steht in [authentication.md](authentication.md#zugang-zum-admin-bereich). Zeiten sind Unix-Millisekunden, die Konten in den Beispielen erfunden.

`GET /v1/admin/accounts/admins` liefert alle Konten mit der Rolle, das eigene eingeschlossen, nach Anzeigename, Anlage und Konto-ID. Konten, deren Löschung begonnen hat, fehlen, `displayName` ist `null` bei einem Konto, das noch keinen hat:

```json
{
  "accounts": [
    { "accountId": "3f1c9a52-6d0e-4b7a-8c21-5e9d7f4a1b60", "displayName": "Erika Beispiel" }
  ]
}
```

`POST /v1/admin/accounts/admin-role` bekommt `{"accountId":"…"}`, auch hier steht die Konto-ID nur im Body ([Entscheidungen](#entscheidungen)):

```json
{
  "hasAdminRole": true,
  "changes": [
    { "isGranted": true, "changedAt": 1767312000000, "changedBy": "Murmli 4711" }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `hasAdminRole` | Boolean | `true`, wenn das Konto die Rolle hat |
| `changes` | Liste | alle Einträge im Protokoll des Kontos, die neuesten zuerst; leer, solange niemand die Rolle über die API geändert hat |
| `changes[].isGranted` | Boolean | `true`, wenn die Rolle vergeben, `false`, wenn sie entzogen wurde |
| `changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos, das geändert hat; `null`, wenn es gelöscht ist |

`POST /v1/admin/accounts/admin-role-changes` vergibt die Rolle mit `{"accountId":"…","isGranted":true}` und entzieht sie mit `false`. Die Antwort hat dieselbe Form und zeigt den Stand nach der Änderung. Geprüft wird in dieser Reihenfolge, jede Ablehnung ändert nichts:

1. 400 `invalid-request`, wenn der Body oder eines seiner Felder fehlt, beim Lesen der Rolle ebenso. Eine `accountId`, die keine UUID ist, und kaputtes JSON bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Ist es das eigene Konto, 409 `own-account-not-allowed`, beim Vergeben wie beim Entziehen.
3. Wurde das eigene Konto seit Beginn der Anfrage gelöscht oder hat seine Löschung begonnen, 410 `account-gone`.
4. Hat das eigene Konto die Rolle seit Beginn der Anfrage verloren, 409 `admin-role-changed`. Die nächste Anfrage bekommt dann 403.
5. Gibt es das andere Konto nicht oder hat seine Löschung begonnen, 404 `account-not-found`. Beim Lesen der Rolle gilt das auch, beim eigenen Konto dort 410 `account-gone`.
6. Hat das Konto die Rolle schon oder schon nicht mehr, 409 `admin-role-changed`.
7. Ist das Konto beim Vergeben [gesperrt](#sperre-eines-kontos), 409 `account-is-locked`.

- Eine Vorgangs-ID gibt es nicht ([Entscheidungen](#entscheidungen)): Ging nur die Antwort verloren, bekommt die Wiederholung 409, und das Protokoll zeigt die eigene Änderung.

### Sperre der KI

Freigeschaltete Konten sehen, für wen die KI gesperrt ist, sperren sie einem anderen Konto und heben die Sperre auf ([#489](https://github.com/Murmli/MurmliV2/issues/489)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AdminAiLockEndpoints`), was die Sperre bewirkt, steht in [ai.md](ai.md#ki-eines-kontos-sperren). Konto-IDs stehen auch hier nur im Body und in den Antworten, Zeiten sind Unix-Millisekunden, Konten und Begründungen in den Beispielen erfunden.

`GET /v1/admin/accounts/ai-locked` liefert alle Konten mit gesperrter KI, das eigene eingeschlossen, in Form und Reihenfolge von `GET /v1/admin/accounts/admins` ([Rolle `admin`](#rolle-admin)).

`POST /v1/admin/accounts/ai-lock` bekommt `{"accountId":"…"}`:

```json
{
  "isLocked": true,
  "changes": [
    { "isLocked": true, "reason": "Erfundene Begründung", "changedAt": 1767312000000, "changedBy": "Murmli 4711" }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `isLocked` | Boolean | `true`, solange die KI des Kontos gesperrt ist |
| `changes` | Liste | alle Einträge im Protokoll des Kontos, die neuesten zuerst; leer, solange niemand die KI gesperrt hat |
| `changes[].isLocked` | Boolean | `true`, wenn die KI gesperrt, `false`, wenn die Sperre aufgehoben wurde |
| `changes[].reason` | Text | Begründung |
| `changes[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `changes[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos, das geändert hat; `null`, wenn es gelöscht ist |

`POST /v1/admin/accounts/ai-lock-changes` sperrt mit `{"accountId":"…","isLocked":true,"reason":"Erfundene Begründung"}` und hebt die Sperre mit `false` auf, auch dann mit einer Begründung. Die Antwort hat dieselbe Form und zeigt den Stand nach der Änderung. Geprüft wird in dieser Reihenfolge, jede Ablehnung ändert nichts:

1. 400 `invalid-request`, wenn der Body oder eines seiner Felder fehlt, beim Lesen der Sperre ebenso, oder wenn `reason` ohne Leerzeichen am Rand leer ist, mehr als 200 Zeichen hat oder das Zeichen U+0000 enthält. Eine `accountId`, die keine UUID ist, und kaputtes JSON bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Ist es das eigene Konto, 409 `own-account-not-allowed`, beim Sperren wie beim Aufheben.
3. Wurde das eigene Konto seit Beginn der Anfrage gelöscht oder hat seine Löschung begonnen, 410 `account-gone`.
4. Gibt es das andere Konto nicht oder hat seine Löschung begonnen, 404 `account-not-found`. Beim Lesen der Sperre gilt das auch, beim eigenen Konto dort 410 `account-gone`.
5. Ist die KI des Kontos schon gesperrt oder schon nicht mehr, 409 `ai-lock-changed`.

- Eine Vorgangs-ID gibt es nicht ([Entscheidungen](#entscheidungen)): Ging nur die Antwort verloren, bekommt die Wiederholung 409, und das Protokoll zeigt die eigene Änderung.
- Begründung und das Konto, das gesperrt hat, stehen nur in diesen Antworten und im [gemeinsamen Protokoll](#gemeinsames-protokoll), nie in einer an die App ([sync.md](sync.md#kontostatus)).

### Sperre eines Kontos

Freigeschaltete Konten sehen, welche Konten ganz gesperrt sind, sperren ein anderes und heben die Sperre auf ([#491](https://github.com/Murmli/MurmliV2/issues/491)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AdminAccountLockEndpoints`), was die Sperre bewirkt, steht in [authentication.md](authentication.md#konto-sperren). Es gilt alles wie bei der [Sperre der KI](#sperre-der-ki), mit eigenen Pfaden und diesen Unterschieden:

- `GET /v1/admin/accounts/locked` liefert alle gesperrten Konten.
- `POST /v1/admin/accounts/lock` und `POST /v1/admin/accounts/lock-changes` antworten zusätzlich mit `hasAdminRole`, also ob das Konto die [Rolle `admin`](#rolle-admin) hat und sich deshalb nicht sperren lässt:

  ```json
  {
    "isLocked": true,
    "hasAdminRole": false,
    "changes": [
      { "isLocked": true, "reason": "Erfundene Begründung", "changedAt": 1767312000000, "changedBy": "Murmli 4711" }
    ]
  }
  ```

- Ist das Konto schon gesperrt oder schon nicht mehr, 409 `account-lock-changed`.
- Zuletzt geprüft: Hat das Konto beim Sperren die Rolle `admin`, 409 `account-has-admin-role`.

### KI-Nutzung eines Kontos

Wie viele Aufträge an die KI ein einzelnes Konto in einem Zeitraum ausgelöst hat ([#495](https://github.com/Murmli/MurmliV2/issues/495)). Der Handler liegt in `Murmli.Backend.Api/Admin` (`AdminAccountAiUsageEndpoints`), was zählt und was fehlt, steht in [ai.md](ai.md#nutzung-je-konto). Die Antwort nennt weder das Konto noch einzelne Aufträge. Die Werte im Beispiel sind erfunden.

`POST /v1/admin/accounts/ai-usage`:

```json
{ "accountId": "3f1c9a52-6d0e-4b7a-8c21-5e9d7f4a1b60", "from": "2026-02-10", "to": "2026-02-11" }
```

Die Antwort:

```json
{
  "from": "2026-02-10",
  "to": "2026-02-11",
  "orders": 3,
  "days": [
    { "day": "2026-02-10", "orders": 3 },
    { "day": "2026-02-11", "orders": 0 }
  ]
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `from`, `to` | Text | erster und letzter Tag des Zeitraums, beide eingeschlossen |
| `orders` | Zahl | Zahl der Aufträge im ganzen Zeitraum |
| `days` | Liste | jeder Tag des Zeitraums, der früheste zuerst, auch ohne Aufträge |
| `days[].orders` | Zahl | Zahl der Aufträge, die an diesem Tag gestartet sind |

Für Tage und Zeitraum, auch für einen fehlenden, gilt dasselbe wie beim [Verbrauch der KI](#verbrauch-der-ki). Geprüft wird in dieser Reihenfolge:

1. 400 `invalid-request`, wenn der Body oder `accountId` fehlt oder der Zeitraum nicht erlaubt ist. Eine `accountId`, die keine UUID ist, ein unlesbares Datum und kaputtes JSON bekommen vorher die 400 des Frameworks ohne Problem-Typ.
2. Gibt es das Konto nicht oder hat seine Löschung begonnen, 404 `account-not-found`, beim eigenen Konto 410 `account-gone`.

### Gemeinsames Protokoll

Freigeschaltete Konten sehen alle Änderungen im Admin-Bereich in einer Liste, auch die von vor diesem Endpunkt ([#516](https://github.com/Murmli/MurmliV2/issues/516)). Die Handler liegen in `Murmli.Backend.Api/Admin` (`AdminChangeLogEndpoints`). Jede Art einer Änderung behält ihr eigenes Protokoll mit seinen Regeln und seinem Endpunkt, hier werden sie nur gemeinsam gelesen, und nichts davon lässt sich ändern oder löschen. Zeiten sind Unix-Millisekunden, Konten und Werte in den Beispielen erfunden.

`POST /v1/admin/change-log` bekommt Filter und Stelle im Body, denn die Konto-ID steht auch hier nie in der URL ([Entscheidungen](#entscheidungen)). Jedes Feld darf fehlen, `{}` liefert die neuesten Einträge aller Bereiche:

```json
{ "area": "creditCorrections", "changedByAccountId": "7b0e2f14-93c8-4d5a-b6f1-0c2a8e4d7f39", "cursor": "CN5IfWb3AAA_HJpSbQ5LeowhXp1_Shtg" }
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `area` | Text oder `null` | nur Einträge dieses Bereichs |
| `changedByAccountId` | Text oder `null` | nur was dieses Konto geändert hat |
| `cursor` | Text oder `null` | `nextCursor` der vorigen Seite, bei denselben Filtern |

Die Antwort, hier die auf `{}`:

```json
{
  "entries": [
    {
      "area": "creditCorrections",
      "amount": 5,
      "changedAt": 1767312000000,
      "changedBy": "Murmli 4711",
      "reason": "Erfundene Begründung",
      "account": { "accountId": "3f1c9a52-6d0e-4b7a-8c21-5e9d7f4a1b60", "displayName": "Erika Beispiel" }
    },
    {
      "area": "aiModels",
      "actionKind": "refineShoppingListItem",
      "oldModel": { "provider": "anthropic", "model": "example-model" },
      "newModel": { "provider": "anthropic", "model": "other-example-model" },
      "changedAt": 1767225600000,
      "changedBy": null,
      "reason": null,
      "account": null
    }
  ],
  "nextCursor": null
}
```

| Feld | Typ | Bedeutung |
| --- | --- | --- |
| `entries` | Liste | höchstens 50 Einträge, die neuesten zuerst |
| `entries[].area` | Text | Bereich, er bestimmt die übrigen Felder des Eintrags |
| `entries[].changedAt` | Zahl | Zeitpunkt der Änderung |
| `entries[].changedBy` | Text oder `null` | aktueller Anzeigename des Kontos, das geändert hat; `null`, wenn es gelöscht ist |
| `entries[].reason` | Text oder `null` | Begründung; `null` in Bereichen ohne eine |
| `entries[].account` | Objekt oder `null` | das Konto, das die Änderung betrifft, mit Konto-ID und aktuellem Anzeigenamen; `null` in Bereichen, die kein einzelnes Konto betreffen |
| `nextCursor` | Text oder `null` | Stelle für die nächste Seite, `null` auf der letzten |

Dazu kommen je Bereich die Angaben aus dem eigenen Protokoll, mit denselben Feldern und Werten wie dort:

| Bereich | Eigenes Protokoll | Felder | Begründung | Betroffenes Konto |
| --- | --- | --- | --- | --- |
| `billingSettings` | [Einstellungen](#einstellungen) | `settingName`, `valueKind`, `oldValue`, `newValue` | nein | nein |
| `aiPrices` | [Preise der KI](#preise-der-ki) | `model`, `oldState`, `newState` | nein | nein |
| `aiModels` | [Modelle der KI](#modelle-der-ki) | `actionKind`, `oldModel`, `newModel` | nein | nein |
| `aiKeys` | [Schlüssel der KI](#schlüssel-der-ki) | `provider`, `name`, `lastCharacters`, `oldPosition`, `newPosition` | nein | nein |
| `aiPause` | [Pause der KI](#pause-der-ki) | `isPaused` | ja | nein |
| `adminRole` | [Rolle `admin`](#rolle-admin) | `isGranted` | nein | ja |
| `aiLock` | [Sperre der KI](#sperre-der-ki) | `isLocked` | ja | ja |
| `accountLock` | [Sperre eines Kontos](#sperre-eines-kontos) | `isLocked` | ja | ja |
| `creditCorrections` | [Buchungen eines Kontos](#buchungen-eines-kontos) | `amount` | ja | ja |
| `minimumAppVersion` | [Mindestversionen festlegen](#mindestversionen-festlegen) | `platform`, `oldVersion`, `newVersion` | ja | nein |

- `settingName` ist der Name der Einstellung, `valueKind` ihre Art wie `kind` in der [Liste der Einstellungen](#einstellungen) und `null`, wenn die Einstellung dort nicht mehr steht, etwa die eines [Produkts](billing.md#einstellungen-je-produkt), das keinen Standard mehr hat.
- Ein Konto ohne Einträge und eine unbekannte ID in `changedByAccountId` ergeben eine leere Liste, keinen Fehler.
- Neue Änderungen verschieben keine spätere Seite und stehen nach dem nächsten Laden der ersten ganz oben. Eine Seite ist kein gemeinsamer Stand aller Protokolle: Eine Änderung, die während des Lesens gespeichert wird, kann darin fehlen, obwohl eine neuere schon dabei ist, und erscheint erst beim nächsten Laden.
- Wird ein Konto gelöscht, bleibt, was es geändert hat, ohne Namen stehen. Was andere an ihm geändert haben, verschwindet mit ihm. Solange die Löschung nur begonnen hat, steht beides noch mit seinem Namen da, obwohl die Endpunkte für ein einzelnes Konto es schon mit 404 `account-not-found` abweisen.
- Im Protokoll fehlt, was kein Mensch über den Admin-Bereich ändert: Änderungen direkt in der Datenbank, die Rolle `admin` über die [Liste der Umgebung](authentication.md#liste-der-umgebung) und Startwerte, die die API selbst anlegt. Auch die [Abfrage bei RevenueCat](#abo-eines-kontos) und abgelehnte Änderungen stehen nicht darin.
- 400 `invalid-request`, wenn der Body fehlt, es den Bereich nicht gibt oder `cursor` nicht lesbar ist. Eine `changedByAccountId`, die keine UUID ist, und kaputtes JSON bekommen die 400 des Frameworks ohne Problem-Typ.

`GET /v1/admin/change-log/authors` liefert jedes Konto, von dem es mindestens einen Eintrag gibt, in der Form und Reihenfolge der [Konten mit der Rolle `admin`](#rolle-admin), gleich ob es die Rolle noch hat. Gelöschte Konten und solche, deren Löschung begonnen hat, fehlen. Die Einträge selbst nennen die Konto-ID dessen, der geändert hat, nie.

## Problem-Typen

Fehler, auf die Clients eigens reagieren, sind Problem Details mit `type` `tag:murmli.de,2026:<code>`, geschrieben per `TypedResults.Problem` (auch ohne JSON im `Accept`-Header mit Body). Clients reagieren auf `type`, nie auf den bloßen Status, weil Proxys und das Framework dieselben Statuscodes erzeugen.

| Code | Status | Header | Quelle |
| --- | --- | --- | --- |
| `service-unavailable` | 503 | `Retry-After` | `GET /app-version`, wenn die Mindestversionen nicht lesbar sind ([Mindestversion der App](#mindestversion-der-app)); `UserTelemetryMiddleware`, wenn der Abruf der Konto-Id, das Schreiben des Tags der letzten Anfrage oder die Vergabe des Anzeigenamens an einer Störung der Datenbank scheitert ([Pipeline](#pipeline)); `/v1/sync`, wenn der Kern an einer Störung der Datenbank scheitert oder die Frist der Anfrage abläuft; `PUT /v1/users/me/display-name`, `GET` und `DELETE /v1/users/me` (auch beim Abschluss einer begonnenen Kontolöschung, das Konto bleibt dann markiert, [authentication.md](authentication.md#konto-löschen)), die Endpunkte des Teilens, die der Abo-Teilung, die zu Credits, die beiden zum Abo und die zu den Einstellungen, zum Verbrauch, zu den Preisen, zu den Modellen, zu den Schlüsseln und zur Pause der KI sowie zu den Mindestversionen der App, zu den Korrekturen von Credits, zum Abo und zu den Buchungen eines Kontos, zur Rolle `admin`, zu den Sperren, zur KI-Nutzung eines Kontos und zum gemeinsamen Protokoll im [Admin-Bereich](#admin-bereich) über `DatabaseDisturbanceFilter` ([Anzeigename](#anzeigename)) |
| `account-gone` | 410 | – | `/v1/sync`, `GET /v1/sync/live`, `PUT /v1/users/me/display-name`, die Endpunkte des Teilens, die der Abo-Teilung, die zu Credits und `POST /v1/users/me/purchases`: kein Konto zu `sub`, die Löschung des Kontos hat begonnen, oder (nicht bei den Endpunkten zu Credits) das Konto wurde während der Anfrage gelöscht. `PUT /v1/admin/settings/{name}` und die Änderungen an den [Preisen](#preise-der-ki), [Modellen](#modelle-der-ki) und [Schlüsseln der KI](#schlüssel-der-ki): nur Letzteres. `POST /v1/admin/accounts/credit-bookings`, `POST /v1/admin/accounts/credit-corrections`, `POST /v1/admin/accounts/subscriptions`, `POST /v1/admin/accounts/subscription-refreshes`, `POST /v1/admin/accounts/admin-role`, `POST /v1/admin/accounts/ai-lock`, `POST /v1/admin/accounts/lock` und `POST /v1/admin/accounts/ai-usage`: ebenso, und nur, wenn sie das eigene Konto nennen. `POST /v1/admin/accounts/admin-role-changes`, `POST /v1/admin/accounts/ai-lock-changes`, `POST /v1/admin/accounts/lock-changes`, `POST /v1/admin/ai/pause-changes` und `PUT /v1/admin/app/minimum-versions/{platform}`: Das eigene Konto wurde währenddessen gelöscht, oder seine Löschung hat begonnen |
| `app-version-unsupported` | 403 | – | jede Anfrage außer `GET /app-version`: Sie nennt eine App, deren Version älter ist als die Mindestversion ihrer Plattform ([Mindestversion der App](#mindestversion-der-app)) |
| `admin-access-missing` | 403 | – | alles unter `/v1/admin`, auch unbekannte Pfade: Das Konto hat keinen Zugang zum Admin-Bereich, es gibt kein Konto zu `sub`, oder die Löschung des Kontos hat begonnen ([Admin-Bereich](#admin-bereich)) |
| `setting-not-found` | 404 | – | `PUT /v1/admin/settings/{name}` und `GET /v1/admin/settings/{name}/changes`: Es gibt keine Einstellung mit diesem Namen ([Einstellungen](#einstellungen)) |
| `setting-value-invalid` | 400 | – | `PUT /v1/admin/settings/{name}`: Der Wert hat die falsche Art oder liegt außerhalb des erlaubten Bereichs |
| `setting-changed` | 409 | – | `PUT /v1/admin/settings/{name}`: Gespeichert ist etwas anderes als `expectedValue`, nichts wurde geändert |
| `ai-model-price-not-found` | 404 | – | `PUT` und `DELETE /v1/admin/ai/prices/{priceId}`: Es gibt keinen Preis mit dieser Id ([Preise der KI](#preise-der-ki)) |
| `ai-model-price-changed` | 409 | – | `PUT` und `DELETE /v1/admin/ai/prices/{priceId}`: Gespeichert ist ein anderer Stand als `expectedState`, oder jemand hat den Preis währenddessen geändert oder gelöscht; nichts wurde geändert |
| `ai-model-price-exists` | 409 | – | `POST /v1/admin/ai/prices` und `PUT /v1/admin/ai/prices/{priceId}`: Das Modell hat ab diesem Tag schon einen anderen Preis, nichts wurde geändert |
| `ai-action-not-found` | 404 | – | `PUT /v1/admin/ai/models/{actionKind}`: Diese Aktion gibt es nicht ([Modelle der KI](#modelle-der-ki)) |
| `ai-model-changed` | 409 | – | `PUT /v1/admin/ai/models/{actionKind}`: Eingetragen ist ein anderes Modell als `expectedModel`, oder jemand hat es währenddessen geändert; nichts wurde geändert |
| `ai-model-not-accepted` | 400 | – | `PUT /v1/admin/ai/models/{actionKind}`: Das Modell besteht den Test nicht, nichts wurde gespeichert; mit dem Feld `reason`: `unknownModel`, `forbidden`, `requestRejected`, `outputTruncated`, `answerUnusable` oder `noUsableKey` ([Modelle der KI](#modelle-der-ki)) |
| `ai-key-not-accepted` | 400 | – | `POST /v1/admin/ai/keys`: Der KI-Anbieter lehnt den Schlüssel ab, nichts wurde gespeichert; mit dem Feld `reason`: `invalid`, `forbidden`, `exhausted` oder `other` ([Schlüssel der KI](#schlüssel-der-ki)) |
| `ai-keys-changed` | 409 | – | `POST /v1/admin/ai/keys`, `PUT /v1/admin/ai/keys/{keyId}/position` und `DELETE /v1/admin/ai/keys/{keyId}`: Gespeichert sind andere Schlüssel oder eine andere Reihenfolge als `expectedKeyIds`, oder es gibt keinen mit dieser Id; nichts wurde geändert |
| `ai-provider-unavailable` | 502 | – | `POST /v1/admin/ai/keys` und `PUT /v1/admin/ai/models/{actionKind}`: Der Test beim KI-Anbieter hat kein Ergebnis, nichts wurde gespeichert |
| `ai-pause-changed` | 409 | – | `POST /v1/admin/ai/pause-changes`: Die KI ist schon pausiert oder läuft schon wieder; nichts wurde geändert ([Pause der KI](#pause-der-ki)) |
| `minimum-app-version-changed` | 409 | – | `PUT /v1/admin/app/minimum-versions/{platform}`: Gespeichert ist etwas anderes als `expectedMinimumVersion`, oder jemand hat die Mindestversion währenddessen geändert; nichts wurde geändert ([Mindestversionen festlegen](#mindestversionen-festlegen)) |
| `account-not-found` | 404 | – | `POST /v1/admin/accounts/credit-corrections` ([Korrekturen von Credits](#korrekturen-von-credits)), `POST /v1/admin/accounts/credit-bookings` ([Buchungen eines Kontos](#buchungen-eines-kontos)), `POST /v1/admin/accounts/subscriptions` und `POST /v1/admin/accounts/subscription-refreshes` ([Abo eines Kontos](#abo-eines-kontos)), `POST /v1/admin/accounts/admin-role` und `POST /v1/admin/accounts/admin-role-changes` ([Rolle `admin`](#rolle-admin)), `POST /v1/admin/accounts/ai-lock` und `POST /v1/admin/accounts/ai-lock-changes` ([Sperre der KI](#sperre-der-ki)), `POST /v1/admin/accounts/lock` und `POST /v1/admin/accounts/lock-changes` ([Sperre eines Kontos](#sperre-eines-kontos)), `POST /v1/admin/accounts/ai-usage` ([KI-Nutzung eines Kontos](#ki-nutzung-eines-kontos)): Es gibt kein Konto mit dieser ID, oder seine Löschung hat begonnen |
| `credit-balance-insufficient` | 409 | – | `POST /v1/admin/accounts/credit-corrections`: Der Abzug ist größer als der Kontostand, nichts wurde gebucht; mit dem Kontostand im Feld `balance` |
| `credit-balance-locked` | 409 | – | `POST /v1/admin/accounts/credit-corrections`: Das Konto ist nach einer Erstattung gesperrt, nichts wurde gebucht |
| `admin-role-changed` | 409 | – | `POST /v1/admin/accounts/admin-role-changes`: Das Konto hat die Rolle `admin` schon oder schon nicht mehr, oder das ändernde Konto hat sie währenddessen verloren; nichts wurde geändert ([Rolle `admin`](#rolle-admin)) |
| `own-account-not-allowed` | 409 | – | `POST /v1/admin/accounts/admin-role-changes`, `POST /v1/admin/accounts/ai-lock-changes` und `POST /v1/admin/accounts/lock-changes`: Die Anfrage nennt das eigene Konto, nichts wurde geändert |
| `ai-lock-changed` | 409 | – | `POST /v1/admin/accounts/ai-lock-changes`: Die KI des Kontos ist schon gesperrt oder schon nicht mehr; nichts wurde geändert ([Sperre der KI](#sperre-der-ki)) |
| `account-lock-changed` | 409 | – | `POST /v1/admin/accounts/lock-changes`: Das Konto ist schon gesperrt oder schon nicht mehr; nichts wurde geändert ([Sperre eines Kontos](#sperre-eines-kontos)) |
| `account-has-admin-role` | 409 | – | `POST /v1/admin/accounts/lock-changes`: Das Konto hat die Rolle `admin` und lässt sich erst nach deren Entzug sperren; nichts wurde geändert ([Sperre eines Kontos](#sperre-eines-kontos)) |
| `account-is-locked` | 409 | – | `POST /v1/admin/accounts/admin-role-changes`: Das Konto ist gesperrt und bekommt die Rolle erst nach dem Aufheben der Sperre; nichts wurde geändert ([Rolle `admin`](#rolle-admin)) |
| `scope-not-found` | 404 | – | Endpunkte des Teilens und Anbieten eines Bereichs in der Abo-Teilung: Bereich unbekannt, persönlich oder ohne aktiven Mitgliedseintrag des Kontos, beim Annehmen eines Angebots des Besitzes auch, wenn die Löschung des Kontos des Besitzers begonnen hat ([Teilen](#teilen)) |
| `not-scope-owner` | 403 | – | Endpunkte des Teilens und Anbieten eines Bereichs in der Abo-Teilung: Das Konto ist Mitglied, aber nicht Besitzer des Bereichs |
| `account-locked` | 403 | – | `PUT /v1/users/me/display-name` mit einem anderen Namen, `POST /v1/invitations/join`, `POST /v1/scopes/{scopeId}/shared-subscription-offer/accept` und in der Abo-Teilung Vorschau, Beitritt, Einladen und Freigeben: Das eigene Konto ist gesperrt ([authentication.md](authentication.md#konto-sperren)); beim Annehmen bleibt das Angebot offen, beim Freigeben der Beitritt |
| `account-may-not-share` | 403 | – | `POST /v1/scopes/{scopeId}/invitations` und `PUT /v1/scopes/{scopeId}/shared-subscription-offer`: Das Konto des Besitzers darf nicht teilen (`mayShare` im [Kontostatus](sync.md#kontostatus)) |
| `account-may-not-take-over-ownership` | 403 | – | `POST /v1/scopes/{scopeId}/ownership-offer/accept`: Das Konto darf keinen Besitz übernehmen (`mayTakeOverOwnership` im [Kontostatus](sync.md#kontostatus)), das Angebot bleibt offen |
| `member-not-found` | 404 | – | `DELETE /v1/scopes/{scopeId}/members/{memberId}` und `PUT /v1/scopes/{scopeId}/ownership-offer`: Die Mitglieds-ID ist im Bereich unbekannt, gehört zu einem ehemaligen Mitglied oder zum Besitzer. `DELETE /v1/shared-subscription/members/{memberId}`: Sie ist in der Abo-Teilung unbekannt oder gehört zu einem ehemaligen Mitglied |
| `ownership-offer-not-found` | 404 | – | `POST /v1/scopes/{scopeId}/ownership-offer/accept`: Das Konto hält im Bereich kein Angebot des Besitzes |
| `owned-scope-limit-reached` | 409 | – | `POST /v1/scopes/{scopeId}/ownership-offer/accept`: Das Konto besitzt schon so viele Bereiche der Art, wie die Grenze eigener Bereiche erlaubt ([sync.md](sync.md#grenzen)); das Angebot bleibt offen |
| `owner-cannot-leave` | 409 | – | `POST /v1/scopes/{scopeId}/leave`: Der Besitzer kann seinen Bereich nicht verlassen, nur löschen |
| `invitation-limit-reached` | 409 | – | `POST /v1/scopes/{scopeId}/invitations`: Der Bereich hat schon `Sync:Membership:MaxValidInvitationsPerScope` gültige Einladungen |
| `invitation-not-found` | 404 | – | Vorschau und Beitritt: Geheimnis unlesbar, Einladung unbekannt, beendet (widerrufen, beim Entfernen eines Mitglieds, beim Beenden des Teilens oder beim Annehmen eines Angebots des Besitzes) oder schon entfernt (einem aktiven Mitglied antworten beide über eine beendete oder abgelaufene Einladung mit 200, bis das Aufräumen sie `Sync:Membership:EndedInvitationRetention` nach ihrem Ablauf entfernt, [sync.md](sync.md#mitgliedschaft)). Vorschau und Beitritt der Abo-Teilung: ebenso, dazu solange der Zahler kein aktives teilbares Abo hat ([Abo-Teilung](#abo-teilung)) |
| `invitation-expired` | 410 | – | Vorschau und Beitritt, auch die der Abo-Teilung: Einladung abgelaufen, solange ihre Zeile besteht |
| `scope-full` | 409 | – | Beitritt, auch durch Annehmen eines Angebots in der Abo-Teilung: Der Bereich hat schon so viele aktive Mitglieder wie seine Grenze ([sync.md](sync.md#grenzen)) |
| `membership-limit-reached` | 409 | – | Beitritt, auch durch Annehmen eines Angebots in der Abo-Teilung, und Anbieten des Besitzes: Das Konto belegt schon `Sync:Membership:MaxForeignScopesPerAccount` Plätze fremder Bereiche (einen je Mitgliedschaft in einem fremden Bereich und je offenem Angebot des Besitzes in einem eigenen, [sync.md](sync.md#besitzwechsel)) |
| `not-shared-subscription-payer` | 403 | – | Übersicht, Einladen, Zurückziehen einer Einladung, Freigeben und Ablehnen eines Beitritts und Entfernen eines Mitglieds in der [Abo-Teilung](#abo-teilung): Das Konto ist nicht der Zahler eines aktiven teilbaren Abos |
| `consent-missing` | 400 | – | Beitritt zur Abo-Teilung: `consent` fehlt oder ist nicht `true` |
| `shared-subscription-join-not-open` | 404 | – | Zurückziehen, Freigeben und Ablehnen eines Beitritts zur Abo-Teilung: Er ist unbekannt, wartet nicht mehr, gehört einem anderen Konto oder zu einer anderen Abo-Teilung, oder das wartende Konto ist beim Freigeben [gesperrt](authentication.md#konto-sperren) oder seine Löschung hat begonnen |
| `shared-subscription-offer-not-open` | 404 | – | Annehmen und Ablehnen eines Bereichs in der Abo-Teilung: Dem Konto ist er nicht angeboten, oder das Angebot ist abgelaufen, schon beantwortet oder verschwunden ([Abo-Teilung](#abo-teilung)) |
| `account-refund-locked` | 409 | – | Vorschau, Beitritt und Freigabe der Abo-Teilung: Das Konto, das beitreten will, ist nach einer Erstattung gesperrt ([billing.md](billing.md#abo-stand)) |
| `already-in-shared-subscription` | 409 | – | Vorschau, Beitritt und Freigabe der Abo-Teilung: Das Konto, das beitreten will, ist Mitglied einer anderen |
| `not-in-shared-subscription` | 409 | – | Austritt aus der Abo-Teilung und Anbieten eines Bereichs: Das Konto gehört zu keiner |
| `payer-cannot-join` | 409 | – | Vorschau, Beitritt und Freigabe der Abo-Teilung: Das Konto, das beitreten will, ist Zahler einer anderen Abo-Teilung |
| `shared-subscription-full` | 409 | – | Vorschau, Beitritt und Freigabe der Abo-Teilung: Sie hat schon ihre Höchstzahl an Personen (`SharedSubscriptionMaximumPersons`, [billing.md](billing.md#einstellungen)) |
| `display-name-invalid` | 400 | – | `PUT /v1/users/me/display-name`: Name ungültig, mit dem Feld `reason`: `empty`, `tooLong` oder `invalidCharacters` (`offensive` reserviert) |
| `display-name-change-limit-reached` | 409 | – | `PUT /v1/users/me/display-name`: Grenze der Änderungen je UTC-Tag erreicht; mit dem Feld `nextChangeAt` (Unix-Millisekunden, die nächste Mitternacht UTC) |
| `request-too-large` | 413 | – | `/v1/sync`: Body über `Sync:MaxRequestBytes` oder mehr Kommandos als `Sync:MaxCommandsPerRequest`; mit den Feldern `maxRequestBytes` und `maxCommandsPerRequest` |
| `rate-limited` | 429 | `Retry-After` | `/v1/sync`: zu viele Anfragen je Gerät oder Konto oder zu viele Kommandos je Konto ([sync.md](sync.md#grenzen)); Endpunkte des Teilens und der Abo-Teilung: zu viele Einladungen, Vorschauen und Beitritte oder übrige Vorgänge je Konto, zusammen gezählt ([Teilen](#teilen)); `GET /v1/sync/live`: zu viele Verbindungsaufbauten je Gerät oder schon die Höchstzahl an Verbindungen des Kontos ([Live-Kanal](#live-kanal)); `POST /v1/users/me/purchases`: zu viele Meldungen je Konto ([Abo](#abo)) |
| `store-unavailable` | 502 | – | `POST /v1/users/me/purchases` und `POST /v1/admin/accounts/subscription-refreshes`: RevenueCat ist nicht erreichbar, antwortet unlesbar oder lehnt die Anfrage ab, oder die Reihenfolge der Antworten ist offen; der gespeicherte Stand bleibt ([Abo](#abo), [Abo eines Kontos](#abo-eines-kontos)) |
| `invalid-request` | 400, 415 | – | `GET /app-version`: Plattform oder Version fehlt oder ist nicht lesbar ([Mindestversion der App](#mindestversion-der-app), 400). `/v1/sync`: Geräte-ID fehlt oder ist keine UUID v4, Body kein JSON oder Rahmen falsch (400); `Content-Type` fehlt (415). `GET /v1/sync/live`: Geräte-ID fehlt oder ist keine UUID v4 (400). `PUT /v1/users/me/display-name`: Body oder `displayName` fehlt (400). Vorschau und Beitritt, auch die der Abo-Teilung: Body oder `secret` fehlt; Anbieten des Besitzes: Body oder `memberId` fehlt; Beitritt, Mitglied entfernen, Verlassen, Teilen beenden, die Vorgänge am Besitz und in der Abo-Teilung die an einem Beitritt und an einem Angebot, Entfernen und Austritt: `Murmli-Operation-Id` fehlt oder ist keine UUID v4, oder unter ihr ist schon etwas anderes gespeichert (400). `GET /v1/credits/bookings`: `cursor` ist nicht lesbar (400). `PUT /v1/admin/settings/{name}`: Body oder `value` fehlt (400). `GET /v1/admin/ai/usage`: Der Zeitraum ist nicht erlaubt ([Verbrauch der KI](#verbrauch-der-ki), 400). `POST /v1/admin/ai/prices`, `PUT` und `DELETE /v1/admin/ai/prices/{priceId}`: Im Body fehlt etwas, oder ein Wert ist nicht erlaubt ([Preise der KI](#preise-der-ki), 400). `PUT /v1/admin/ai/models/{actionKind}`: ebenso ([Modelle der KI](#modelle-der-ki), 400). `POST /v1/admin/ai/keys`, `PUT /v1/admin/ai/keys/{keyId}/position` und `DELETE /v1/admin/ai/keys/{keyId}`: ebenso ([Schlüssel der KI](#schlüssel-der-ki), 400). `POST /v1/admin/ai/pause-changes`: ebenso ([Pause der KI](#pause-der-ki), 400). `PUT /v1/admin/app/minimum-versions/{platform}`: Der Body fehlt, ein Wert ist nicht erlaubt, oder es gibt die Plattform nicht ([Mindestversionen festlegen](#mindestversionen-festlegen), 400). `POST /v1/admin/accounts/search` und `POST /v1/admin/accounts/credit-corrections`: ebenso, bei der Korrektur auch, wenn `Murmli-Operation-Id` fehlt oder keine UUID v4 ist ([Korrekturen von Credits](#korrekturen-von-credits), 400). `POST /v1/admin/accounts/credit-bookings`: Body oder `accountId` fehlt, oder `cursor` ist nicht lesbar (400). `POST /v1/admin/accounts/subscriptions` und `POST /v1/admin/accounts/subscription-refreshes`: Body oder `accountId` fehlt (400). `POST /v1/admin/accounts/admin-role`, `POST /v1/admin/accounts/admin-role-changes`, `POST /v1/admin/accounts/ai-lock`, `POST /v1/admin/accounts/ai-lock-changes`, `POST /v1/admin/accounts/lock` und `POST /v1/admin/accounts/lock-changes`: Body oder eines seiner Felder fehlt, bei den Änderungen der beiden Sperren auch, wenn die Begründung nicht erlaubt ist (400). `POST /v1/admin/accounts/ai-usage`: Body oder `accountId` fehlt, oder der Zeitraum ist nicht erlaubt ([KI-Nutzung eines Kontos](#ki-nutzung-eines-kontos), 400). `POST /v1/admin/change-log`: Der Body fehlt, es gibt den Bereich nicht, oder `cursor` ist nicht lesbar ([Gemeinsames Protokoll](#gemeinsames-protokoll), 400) |

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Präfix per `MapGroup` statt Asp.Versioning | Asp.Versioning hat noch kein Release für .NET 11, sein OpenAPI-Paket hängt an Microsoft.OpenApi 2.x, ASP.NET Core 11 braucht 3.x. Der Wechsel ist [#68](https://github.com/Murmli/MurmliV2/issues/68) und behält Pfade und Dokumentnamen. |
| Route-Handler beim Build erzeugt (`EnableRequestDelegateGenerator`) statt zur Laufzeit übersetzt | Grund und Messung stehen in [ci.md](ci.md#entscheidungen). Ein leerer Wert eines optionalen Query-Parameters, der kein String ist (`?from=`, `?removeFromLists=`), gilt dadurch als nicht angegeben; zur Laufzeit übersetzt wäre er eine 400. |
| Kein `WithGroupName("v1")` | Mit nur dem Dokument `v1` landen alle Endpunkte ohnehin darin, ab einer zweiten Version setzt Asp.Versioning die Gruppennamen. |
| Schalter `OpenApi:Enabled` statt `IsDevelopment()` | Die API läuft in Azure Dev als Production, `Development` setzt nur `aspire run` über die launchSettings. |
| Problem Details über `AddProblemDetails()` | `UseExceptionHandler()` ohne Pfad braucht den `IProblemDetailsService`. Über ihn schreiben auch `TypedResults.ValidationProblem` (400) und `TypedResults.Problem` (502 beim Löschen des Kontos, 503 bei einer Störung der Datenbank, 400, 410, 413, 415 und 429 von `/v1/sync`, 400, 403, 409 und 410 beim Setzen des Anzeigenamens, 400, 403, 404, 409, 410 und 429 der Endpunkte des Teilens und der Abo-Teilung, 400, 410 und 429 des Live-Kanals, 400 und 410 der Endpunkte zu Credits, 410, 429 und 502 beim Melden eines Kaufs, 403 bei einer zu alten App, 400 und 503 von `GET /app-version`, 403 unter `/v1/admin`, 400, 404, 409 und 410 der Endpunkte zu den Einstellungen, zu den Preisen der KI, zu den Korrekturen von Credits, zur Rolle `admin` und zu den Sperren dort, 400, 409 und 410 der Endpunkte zur Pause der KI und zu den Mindestversionen der App dort, 400, 409, 410 und 502 der Endpunkte zu den Modellen und zu den Schlüsseln der KI dort, bei den Modellen auch 404, 400 beim Verbrauch der KI dort, 400, 404 und 410 beim Abo, bei den Buchungen und bei der KI-Nutzung eines Kontos dort, bei der Abfrage des Abos auch 502) samt `traceId`, ohne JSON im `Accept`-Header schreiben die beiden ihre Problem Details selbst. Ebenso die 500 der `UserTelemetryMiddleware`, ohne JSON im `Accept`-Header wie die des Handlers ohne Body. |
| Zahlen im JSON der API streng (`ConfigureHttpJsonOptions` mit `NumberHandling = JsonNumberHandling.Strict`) | Eine Zahl in einem String gilt wie im Rahmen von `/v1/sync` als falscher Typ; Bodys, die Minimal API bindet, lesen Zahlen nur als Zahlen (derzeit binden `PUT /v1/users/me/display-name`, Vorschau, Beitritt und das Anbieten des Besitzes, Vorschau und Beitritt der Abo-Teilung, `PUT /v1/admin/settings/{name}`, die Änderungen an den [Preisen](#preise-der-ki), [Modellen](#modelle-der-ki) und [Schlüsseln der KI](#schlüssel-der-ki), an ihrer [Pause](#pause-der-ki) und an den [Mindestversionen der App](#mindestversionen-festlegen) und die Endpunkte zu den [Korrekturen von Credits](#korrekturen-von-credits), zum [Abo](#abo-eines-kontos) und zu den [Buchungen eines Kontos](#buchungen-eines-kontos), zur [Rolle `admin`](#rolle-admin), zu den Sperren [der KI](#sperre-der-ki) und [eines Kontos](#sperre-eines-kontos) und zur [KI-Nutzung eines Kontos](#ki-nutzung-eines-kontos) einen Body, mit Zahlen nur die Preise, das Verschieben eines Schlüssels und eine Korrektur). Das OpenAPI-Dokument beschreibt Zahlen als `integer` bzw. `number` statt als Zahl oder String mit `pattern`, was ein Client-Generator für Flutter sonst für jede Zahl übernähme. Gemeint ist nur `JsonNumberHandling.Strict`, nicht die Vorgabe `JsonSerializerOptions.Strict`. Verworfen: die Web-Standards (`AllowReadingFromString`). |
| Suchbegriff im Query-String | Suchbegriffe sind keine Gesundheitsdaten, „Keine Gesundheitsdaten in URLs“ greift nicht. |
| Tage in [Verbrauch](#verbrauch-der-ki), [Preisen](#preise-der-ki) und [Nutzung der KI](#ki-nutzung-eines-kontos) als `yyyy-MM-dd`, den Zeitraum ohne Angabe bestimmt der Server | Ein Kalendertag ist kein Zeitpunkt: Als Unix-Millisekunden müsste jeder Client die deutsche Zeitzone selbst umrechnen. Heute nach der Uhr des Browsers wäre in einer anderen Zeitzone oder mit falscher Uhr ein anderer Tag, und nur mit dem `TimeProvider` des Servers lässt es sich testen. |
| Preise und Kosten der KI als Zahl | Ein Betrag hat höchstens 12 Ziffern, eine Zahl in JavaScript hält ihn genau, und Kosten zeigt der Admin-Bereich nur an, ohne sie zu addieren. Verworfen: Text wie bei den Einstellungen (nötig ist er dort nur, um auch einen ungültigen Eintrag zu zeigen, und ungültige Beträge lässt die Tabelle nicht zu). |
| Ein Preis der KI im Pfad nur mit seiner Id, der erwartete Stand auch beim Löschen im Body | Pfad und Query stehen im Span der Anfrage, Modell und Beträge gehören dort nicht hin ([telemetry.md](telemetry.md#ki)). Verworfen: Modell und Tag im Pfad, der erwartete Stand in der Query. |
| Kontosuche, Korrektur, Buchungen, Abo, Rolle, Sperren und KI-Nutzung eines Kontos und das gemeinsame Protokoll im Admin-Bereich als `POST` mit Begriff und Konto-ID im Body | Pfad und Query stehen im Span der Anfrage ([telemetry.md](telemetry.md#abo-und-credits)), neben der `UserId` dessen, der sucht. Welches fremde Konto er ansieht, nach welchem Namen er sucht und wessen Änderungen er filtert, gehört dort nicht hin. Verworfen: `GET` mit der Konto-ID im Pfad und dem Begriff in der Query wie bei der [Produktsuche](#produktsuche). |
| Problem-Typen als `tag:`-URI | `type` ist der Bezeichner aus RFC 9457, eine Tag-URI (RFC 4151) ist für Bezeichner ohne Seite dahinter gedacht. Verworfen: nur der Status, ein eigenes Feld `code`, `https:`-URIs ohne Seite. |
| `Retry-After` der 503 mit Zufall | Verteilt die Rückkehr wartender Geräte, damit sie nach einer Störung nicht alle im selben Moment wiederkommen. Die 429 nennt dagegen die Wartezeit ihres Limits ohne Zufall: Jedes Gerät und jedes Konto hat eigene Zähler, eine gemeinsame Rückkehr aller Geräte gibt es dort nicht. |
| Body von `/v1/sync` ohne Parameter-Binding | Das Binding liefe vor der Prüfung von Konto und Geräte-ID, und ein strenges Lesen (`JsonSerializerOptions.Strict`, doppelte Felder) machte aus einem fehlerhaften Kommando die 400 der ganzen Anfrage, die die App endlos wiederholt. |
| `[FromServices]` an den Diensten von `/v1/sync` | Ohne Binding-Quelle hielte Minimal API einen nicht registrierten Typ für den Body. |
| Rate-Limits im Endpunkt, keine Middleware zum Rate Limiting | Kommandos je Konto braucht ohnehin den Endpunkt, der als Einziger ihre Zahl kennt; die Middleware (`AddRateLimiter`, `UseRateLimiter`) wäre ein zweiter Mechanismus daneben, und vor `UserTelemetryMiddleware` eingehängt käme jede 429 ohne `UserId`. Zur Stelle in der Reihenfolge: [sync.md](sync.md#entscheidungen). |
| Schlüssel des Fensters je Gerät als String aus Konto- und Geräte-ID | Die Geräte-ID wählt das Gerät, und der Hash eines `Guid` hat keinen Zufallsanteil: Mit Geräte-IDs gleichen Hashs verlängerte ein Konto jede Suche im `Dictionary` des `PartitionedRateLimiter`, und unter dessen Sperre warten alle Anfragen. Für String-Schlüssel wechselt `Dictionary` nach zu vielen Kollisionen auf zufällige Hashes. Verworfen: das Tupel `(Guid, Guid)` (sein Hash kombiniert die ungesäten Hashes beider IDs). |
| Fenster je Gerät vor dem Fenster je Konto, das Fenster je Konto vorher nur geprüft | So verbraucht ein Gerät in einer Schleife nicht die Anfragen der übrigen Geräte des Kontos. Eine neue Geräte-ID legt einen Eintrag im `PartitionedRateLimiter` an, der rund 70 s bleibt (bis 10 s nach dem Ende seines Fensters), und mit jedem neuen oder entfernten Eintrag kopiert dessen Takt von 100 ms alle Einträge unter der Sperre, die jede Anfrage braucht. Neue Einträge je Gerät entstehen nur, solange das Konto noch Anfragen frei hat (vorher prüft der Endpunkt das Fenster je Konto, ohne eine Erlaubnis zu nehmen), je Konto und Minute kaum mehr als `Sync:RateLimits:AccountRequestsPerMinute`. Verworfen: zuerst eine Erlaubnis je Konto nehmen (ein Gerät in einer Schleife verbrauchte die Anfragen des Kontos), das Fenster je Gerät ohne vorherige Prüfung des Kontos (ein Konto, das seine Anfragen verbraucht hat, legte mit wechselnden Geräte-IDs weiter Einträge an, begrenzt nur durch die Anfragen, die eine Instanz bedient). Grenzen am Eingang kommen mit [#140](https://github.com/Murmli/MurmliV2/issues/140). |
| Tokens für Kommandos vor der Verarbeitung, für jedes Kommando der Anfrage | Nur so hält die Grenze auch bei gleichzeitigen Anfragen eines Kontos. Die Tokens gelten auch für Kommandos, die die Anfrage danach nicht verarbeitet (Zeit für Kommandos abgelaufen, nach einem `failed`, 503, 410); sendet das Gerät sie erneut, zahlt es noch einmal. Verworfen: Tokens für nicht verarbeitete Kommandos zurückgeben (der Token Bucket des `PartitionedRateLimiter` kann keine Tokens zurücknehmen), erst nach der Verarbeitung abrechnen (gleichzeitige Anfragen könnten die Grenze gemeinsam überschreiten). |
| Kein Abfangen von `ObjectDisposedException` aus `SyncRateLimiter` | Entfernt der Takt des `PartitionedRateLimiter` einen Eintrag, der 10 s ungenutzt war, genau zwischen dem Nachschlagen und der Erlaubnis, zählt eine Erlaubnis vor dem Entsorgen des Eintrags auf ihm, und die Anfrage bleibt ungezählt; danach wirft sie `ObjectDisposedException`, und die Anfrage scheitert mit 500 (Log `UnhandledException`). Das braucht eine Anfrage genau in dem Schritt von 100 ms, in dem ihr Eintrag wegfällt, und das Gerät wiederholt eine 500 wie jeden anderen Status ([sync.md](sync.md#fehler-der-ganzen-anfrage)); hingenommen als selten. Verworfen: mit neuem Nachschlagen wiederholen (Code, den kein Test über HTTP erreicht). |
| `Accept-Encoding` per `StringWithQualityHeaderValue.TryParseStrictList` | Ein Header mit einem fehlerhaften Eintrag gilt als nicht lesbar, die Antwort bleibt unkomprimiert ([sync.md](sync.md#kompression)). Verworfen: `GetTypedHeaders().AcceptEncoding` (liest nachsichtig, macht etwa aus `gzip;q=2` einen Eintrag `2` und wertet `gzip, br;q=bogus` als gzip). |
| Grenze für Änderungen des Anzeigenamens je UTC-Tag in `identity.users`, Antwort 409 statt 429 | Die Grenze ist fachlich, kein Schutz vor Last: Sie muss Scale to Zero (`MinReplicas = 0`) und mehrere Instanzen überstehen, deshalb zählt die Datenbank statt des Speichers, und eine 429 behandelte die App wie jede andere mit Warten und Wiederholen. Ein Kalendertag gibt der App einen festen Zeitpunkt für `nextChangeAt`. Das Bestätigen des unveränderten Namens zählt nicht. Verworfen: ein rollierendes Fenster von 24 Stunden (ein Zeitpunkt je Änderung, ein weniger vorhersehbarer Zeitpunkt für die App), ein Rate-Limit im Speicher. |
| Fehler beim Setzen des Anzeigenamens als Problem Details statt 200 mit einem Ergebnis | Clients reagieren auf `type` wie bei jedem anderen Fehler, und 200 bleibt der eine Erfolg mit dem Body von `GET /v1/users/me`. Verworfen: 200 mit einem Feld für das Ergebnis (jeder Client müsste jede 200 auswerten). |
| Body von `PUT /v1/users/me/display-name` per Minimal API gebunden | Anders als bei `/v1/sync` läuft vor dem Body keine Prüfung, die das Binding überholen würde, und ein kaputter Body betrifft nur diese eine Anfrage. Kaputtes JSON bekommt die 400 des Frameworks ohne Problem-Typ; die App sendet nur `DisplayNameRequest`. |
| Störungen der Datenbank außerhalb von `/v1/sync` per Endpunktfilter `DatabaseDisturbanceFilter` | Ein `IExceptionHandler` unterdrückte für die Exceptions, die er behandelt, den Log `UnhandledException` samt `UserId`, solange `SuppressDiagnosticsCallback` nicht angepasst ist; der Filter läuft im Scope mit `UserId` und loggt selbst `DatabaseUnavailable`. Verworfen: ein `IExceptionHandler`, Störungen in jedem Handler einzeln abfangen. |
| Ablehnungen des Teilens als Problem Details statt 200 mit einem Ergebnis | Wie beim Anzeigenamen reagieren Clients auf `type`, und eine Ablehnung ändert nichts. Verworfen: 200 mit einem Feld für das Ergebnis wie bei Kommandos des Abgleichs. |
| Keine Vorgangs-ID beim Erzeugen einer Einladung | Der Server speichert das Geheimnis nicht, eine Wiederholung mit derselben ID könnte den Link nicht noch einmal liefern. Eine Wiederholung nach ausgebliebener Antwort erzeugt deshalb eine weitere Einladung, die in der Liste steht und sich widerrufen lässt. |
| Vorgangs-ID der Vorgänge an der Mitgliedschaft im Header `Murmli-Operation-Id`, Ergebnis gespeichert | Eine Wiederholung nach verlorener Antwort muss die erste Antwort bekommen, auch wenn die Einladung inzwischen beendet oder ein entferntes Mitglied wieder beigetreten ist; der Kern speichert das Ergebnis wie das eines Kommandos in `sync.processed_commands`. Im Header bleibt der Body fachlich, und dieselbe Prüfung gilt für jeden Vorgang an der Mitgliedschaft, auch für die ohne Body. Verworfen: die ID im Body oder in der Query, Idempotenz nur über den Zustand (eine verspätete Wiederholung wirkte nach einer zwischenzeitlichen Änderung noch einmal). |
| Vorgangs-ID einer Korrektur im selben Header, gemerkt an der Buchung | Der Kontostand hält zu jeder Buchung ihren Vorgang ohnehin fest, in derselben Transaktion ([billing.md](billing.md#buchen)). Eine Wiederholung bekommt deshalb das Konto von jetzt statt der ersten Antwort. Verworfen: `sync.processed_commands` wie bei den Vorgängen an der Mitgliedschaft (der Kontostand kennt den Abgleich nicht, und das Aufräumen entfernt die Zeilen dort nach ihrer Frist). |
| Bodys von Vorschau und Beitritt per Minimal API gebunden | Wie beim Anzeigenamen betrifft ein kaputter Body nur diese eine Anfrage; die 400 des Frameworks kommt dann vor Konto, Header und Rate-Limit. Die App sendet nur `InvitationSecretRequest`. |
| `isMember` in der Vorschau | Ein Mitglied, das einen Link erneut öffnet, bekommt die Vorschau auch nach dem Ende der Einladung, bis das Aufräumen sie entfernt, und die App kann den Bereich öffnen statt einen Fehler zu zeigen. Verworfen: für Mitglieder dieselben Ablehnungen wie für alle anderen. |
| Link vom Server gebaut, Geheimnis im Fragment | Die App muss das Format nicht kennen, und der Pfad `/invite` steht für die Links in der App ([#145](https://github.com/Murmli/MurmliV2/issues/145)) fest; ihn nach einem Release der App zu ändern, bräche alte Links, ebenso `/family` für die Abo-Teilung. Das Fragment erreicht keinen Server und kein Zugriffslog. Verworfen: das Geheimnis in Pfad oder Query. |
| Rolle aus der gespeicherten Zeile, `mayInvite` daneben | Ein Zahler, dessen Abo gerade nicht aktiv oder nicht teilbar ist, bleibt der Zahler seiner Abo-Teilung und kann nur nicht einladen. Verworfen: nur eine Rolle (die App könnte das nicht unterscheiden). |
| Einwilligung beim Beitritt zur Abo-Teilung geprüft, nicht gespeichert | Einen Beitritt gibt es nur mit ihr, er belegt sie schon. |
| Exceptions der eigenen Anweisungen in `UserTelemetryMiddleware` selbst behandelt | `UseExceptionHandler()` steht nach ihr, damit unbehandelte Exceptions `UserId` tragen; ihre eigenen Anweisungen liegen davor und kämen sonst als 500 ohne Body bei Kestrel an. Verworfen: ein zweites `UseExceptionHandler()` vor der Middleware (sein Log käme nach dem Ende des Scopes ohne `UserId`, bei begonnener Antwort loggte ein zweiter Handler `UnhandledException` erneut), das Schreiben des Tags in einer eigenen Middleware nach `UseExceptionHandler()` (die Abfrage der Konto-Id bliebe unbehandelt). |
| Pfad `/v1/credits`, nicht unter `/v1/users/me` | Ein Mitglied einer Abo-Teilung bezahlt aus dem Kontostand des Zahlers ([#287](https://github.com/Murmli/MurmliV2/issues/287)), er gehört nicht zum eigenen Konto. |
| Preise als Liste von Objekten | Ein Eintrag kann später weitere Felder bekommen. Verworfen: ein Objekt mit der Kennung als Schlüssel und dem Preis als Wert. |
| Verlauf seitenweise ab einer Stelle (Zeitpunkt und Id), fest 50 Buchungen je Seite | Neue Buchungen verschieben keine spätere Seite, und eine andere Größe braucht kein Update der App, weil sie nur `nextCursor` folgt. Verworfen: ein Offset (jede neue Buchung verschöbe alle Seiten), die Id der Buchung als Cursor mit Nachschlagen (eine unbekannte Id gäbe eine leere Seite statt eines Fehlers), eine Spalte mit fortlaufender Nummer (sie folgt dem Einfügen, ein Verfall gehört aber an sein Datum), ein Parameter für die Größe (er ließe sich nach dem ersten Live-Gang nicht mehr entfernen). |
| Cursor weder signiert noch an das Konto gebunden | Die Abfrage filtert immer auf den Kontostand, der für das Konto bezahlt, und bei Aufträgen auf die eigenen, ein fremder oder erfundener Cursor ist deshalb nur eine andere Stelle in dem Verlauf, den das Konto ohnehin sieht. Bei den [Buchungen eines Kontos](#buchungen-eines-kontos) im Admin-Bereich filtert sie ebenso auf das Konto aus dem Body. |
| 400 bei einem nicht lesbaren Cursor statt der ersten Seite | Die erste Seite noch einmal zu liefern, zeigte Buchungen in der App doppelt. |
| Kauf melden ohne Body, Antwort erst nach dem Speichern | Was die App über ihren Kauf weiß, ist keine Grundlage für Credits, und nach der 200 passt der Kontostand schon zum Kauf. Verworfen: nur auf das Ereignis von RevenueCat warten (es kommt später oder gar nicht, und lokal nie). |
| Ereignisse von RevenueCat nur speichern, später verarbeiten | RevenueCat bricht eine langsame Zustellung ab und gibt nach wenigen Versuchen auf. Verworfen: in der Anfrage verarbeiten (ein Ausfall der API von RevenueCat ließe dann auch die Zustellung scheitern). |
| Ereignisse von RevenueCat mit gemeinsamer 401 und ohne Zeitfenster für die Signatur | Die Antwort verrät nicht, welche der beiden Prüfungen scheiterte. Ein Zeitfenster schützte vor nichts, was die Id des Ereignisses nicht schon abfängt, und RevenueCat dokumentiert nicht, ob eine erneute Zustellung eine neue Zeit bekommt. |
| Weder Id noch Vorgang einer Buchung in der Antwort | Der Vorgang enthält Ids von Chargen und Aufträgen, und die App braucht beides nicht. Als neue Felder können sie später dazukommen. |
| Zugang zum Admin-Bereich per Middleware auf dem Präfix `/v1/admin` | Sie schützt auch einen Endpunkt, der versehentlich außerhalb von `adminEndpoints` liegt, und unbekannte Pfade, antwortet vor dem Binding und nutzt das Konto, das `UserTelemetryMiddleware` schon gelesen hat. Verworfen: eine Policy an der Gruppe (sie liefe vor `UserTelemetryMiddleware` und bräuchte eine zweite Abfrage, deren Störungen als 500 ohne Body bei Kestrel endeten, oder eine andere Reihenfolge für alle Anfragen), ein Endpunktfilter an der Gruppe (er läuft erst nach dem Binding, ein kaputter Body bekäme 400 statt 403). Beide schützten nur, was in der Gruppe liegt. |
| 403 statt 410 unter `/v1/admin` auch für ein Konto, dessen Löschung begonnen hat | Für den Admin-Bereich zählt nur, dass es keinen Zugang gibt, und eine Prüfung vor allen Endpunkten genügt. Verworfen: 410 `account-gone` wie an den übrigen Endpunkten (ein zweiter Ausgang, auf den der Admin-Bereich gleich reagierte). |
| Keine Vorgangs-ID beim Ändern der [Rolle `admin`](#rolle-admin), der [Sperre der KI](#sperre-der-ki), der [Sperre eines Kontos](#sperre-eines-kontos) und der [Pause der KI](#pause-der-ki) | Es gibt nur zwei Zustände: Der gewünschte nennt zugleich den, den die Person gesehen hat. Gilt er schon, ändert sich nichts, und eine Wiederholung schreibt keinen zweiten Eintrag, anders als eine Korrektur, die ohne Vorgangs-ID zweimal buchte. Preis: Auch nach einer verlorenen Antwort kommt 409, was gilt, zeigen dann Stand und Protokoll. Eine Änderung, die dazwischen wieder rückgängig gemacht wurde, meldet die API nicht, die Wiederholung gilt dann als neue und steht im Protokoll, wie beim [Modell einer Aktion](database.md#ki). Verworfen: eine Vorgangs-ID wie bei den Korrekturen (eine Spalte mehr und Regeln für jeden Client, wann er sie wiederverwendet, für einen Fall, den das Protokoll zeigt). |
| [Abfrage der Abos](#abo-eines-kontos) im Admin-Bereich ohne Rate-Limit, Vorgangs-ID und Eintrag in einem Protokoll | Nur Konten mit der Rolle `admin` erreichen sie, das Limit von RevenueCat zeigt sich als 502, und eine Wiederholung bucht nichts doppelt. In ein Protokoll gehört sie nicht, weil kein Mensch etwas entscheidet: Gespeichert wird nur, was RevenueCat antwortet. Verworfen: das Rate-Limit beim [Melden eines Kaufs](#kauf-melden) mitbenutzen (die Abfrage nähme der Person ihre eigenen Meldungen). |
| 409 statt 403, wenn das Konto, das die [Rolle `admin`](#rolle-admin) ändert, sie währenddessen selbst verliert | 403 `admin-access-missing` kommt unter `/v1/admin` nur aus `AdminAccessMiddleware`, und die trifft schon die nächste Anfrage. Verworfen: 403 `admin-access-missing` auch vom Endpunkt (eine zweite Stelle, die über den Zugang entscheidet). |
| [Gemeinsames Protokoll](#gemeinsames-protokoll) aus einer Abfrage je Bereich, gemischt im Speicher | Ein neuer Bereich ist eine eigene Abfrage mit eigenen Typen und lässt die anderen unberührt. Verworfen: `UNION ALL` in der Datenbank (jede Abfrage müsste die Spalten aller Bereiche füllen, und ein zweites Mapping machte daraus wieder Einträge). Gemessen am 2027-01-01 mit erfundenen Daten: eine Seite bei 300 Einträgen je Protokoll und 1.000 Korrekturen 15 bis 23 ms, ein `UNION ALL` über nur vier der Protokolle 5 ms, bei 10.000 und 20.000 77 bis 149 ms gegen 46 bis 114 ms. |
| Cursor des [gemeinsamen Protokolls](#gemeinsames-protokoll) mit Ticks statt Millisekunden | Anders als bei [Buchungen](billing.md#lesen-für-die-app) speichern die Protokolle Mikrosekunden. Ein Cursor mit Millisekunden ließe auf der nächsten Seite Einträge aus derselben Millisekunde aus. |
| Ein Eintrag im [gemeinsamen Protokoll](#gemeinsames-protokoll) hat nur die Felder seines Bereichs (`area`) | Sie heißen wie im eigenen Protokoll. Verworfen: eine Form mit den Feldern aller Bereiche (`null` hieße darin mal „kein alter Wert“, mal „gibt es hier nicht“) und fertige Sätze von der API (sie liefert Kennungen, Texte stehen in der Oberfläche). |
| Plattform und Version der App in zwei eigenen Headern | So nennt sie jede Anfrage gleich, auch eine ohne Body, und die Prüfung kommt ohne den Endpunkt aus. Verworfen: im `User-Agent` (er bräuchte ein eigenes Format und einen Parser dafür). |
| `AppVersionMiddleware` nach `UseCors()` und vor `UseAuthentication()` | Eine zu alte App mit abgelaufener Anmeldung sähe sonst nur die 401, und eine Ablehnung trägt noch die Freigabe für den Admin-Bereich. |
| `GET /app-version` ohne API-Version und per `ShortCircuit()` | Auch eine App, deren API-Version es nicht mehr gibt, muss fragen können. Weil das Routing den Endpunkt selbst ausführt, nimmt ihn nichts anderes von der Ablehnung aus, und ein mitgesendetes Token kostet keinen Abruf des Kontos in `UserTelemetryMiddleware`. Verworfen: `AppVersionMiddleware` per `UseWhen` nur für andere Pfade (eine zweite Stelle, die den Pfad kennt, und der Abruf des Kontos bliebe). |
| Mindestversionen im Speicher, eine Abfrage für alle Wartenden, auch ein Fehlschlag gemerkt | Die Abfrage ist anonym: So löst sie höchstens eine Abfrage der Datenbank je Minute und Instanz aus, während einer Störung eine alle 10 Sekunden. Keine Anfrage bricht das gemeinsame Lesen ab, deshalb begrenzt es eine eigene Zeitgrenze. Verworfen: je Anfrage lesen, regelmäßig im Hintergrund lesen (Abfragen auch dann, wenn keine App fragt). |
| Ohne lesbare Mindestversionen lehnt die API niemanden ab | Eine Störung der Datenbank darf keine App sperren, die noch unterstützt wird. Verworfen: die zuletzt gelesenen Werte weiter nutzen (eine gerade entfernte Mindestversion sperrte Apps dann bis zum Ende der Störung). |
| Keine Vorgangs-ID beim Ändern der [Mindestversion der App](#mindestversionen-festlegen) | An ihrer Stelle steht `expectedMinimumVersion`: Eine Wiederholung nennt noch die alte Mindestversion, bekommt 409 und schreibt keinen zweiten Eintrag. Preis wie bei der [Rolle `admin`](#rolle-admin): Auch nach einer verlorenen Antwort kommt 409, und eine Änderung, die dazwischen wieder rückgängig gemacht wurde, meldet die API nicht, die Wiederholung gilt dann als neue und steht im Protokoll. Verworfen: eine Vorgangs-ID wie bei den Korrekturen, aus denselben Gründen wie bei der Rolle. |
| `expectedMinimumVersion` als Text verglichen, nicht als Version gelesen | Ein gespeicherter Wert in falscher Form setzt die Prüfung für beide Plattformen aus und ließe sich sonst nicht über die API ersetzen. |
| 400, wenn `minimumVersion` oder `expectedMinimumVersion` fehlt (`JsonRequired`) | `null` heißt „keine Mindestversion“. Ein vergessenes Feld entfernte sie sonst. Preis: die 400 des Frameworks ohne Problem-Typ. |
| 400 `invalid-request` statt 404 bei einer unbekannten Plattform | Die Plattformen sind eine feste Menge, kein Client reagiert eigens auf eine unbekannte. Verworfen: ein eigener Problem-Typ wie `setting-not-found`. |
| Werte der Einstellungen als Text, auch Zahlen und Ja oder Nein | Es ist die Schreibweise der Tabelle, und `expectedValue` lässt sich so genau mit dem gespeicherten Text vergleichen, auch mit einem ungültigen. Verworfen: je Art ein eigener JSON-Typ (ein ungültiger Eintrag ließe sich darin nicht zeigen). |
