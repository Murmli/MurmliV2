# Abgleich

Vertrag zwischen App und API für den Abgleich ([#122](https://github.com/Murmli/MurmliV2/issues/122)), Aufbau und Begriffe in [#121](https://github.com/Murmli/MurmliV2/issues/121). Ein einziger Endpunkt nimmt die wartenden Kommandos eines Geräts an und liefert in derselben Antwort, was sich seit dessen Token geändert hat; ein neuer Datentyp braucht keinen neuen Endpunkt. Der Server entscheidet: Das Gerät wendet eigene Änderungen sofort an, Konfliktregeln gibt es nur am Server. Er liefert den aktuellen Stand geänderter Datensätze statt Änderungsfolgen, ein vollständiger Stand repariert jede Abweichung. Jede Anfrage darf beliebig oft wiederholt werden, ohne dass etwas doppelt wirkt, und kein Kommando hält die Warteschlange auf Dauer auf.

Die App hat den Kern des Abgleichs aus [#124](https://github.com/Murmli/MurmliV2/issues/124) ([Kern der App](#kern-der-app)), die Steuerung der Runden aus [#126](https://github.com/Murmli/MurmliV2/issues/126) ([Steuerung der Runden](#steuerung-der-runden)), die Telemetrie aus [#139](https://github.com/Murmli/MurmliV2/issues/139) ([Telemetrie der App](#telemetrie-der-app)) und die Anbindung der Einstellungen des Kontos aus [#195](https://github.com/Murmli/MurmliV2/issues/195) ([Einstellungen in der App](#einstellungen-in-der-app)). Der Server meldet jede festgeschriebene Änderung an die betroffenen Konten ([#125](https://github.com/Murmli/MurmliV2/issues/125), [Betroffene Konten](#betroffene-konten)), jede Instanz der API hört diese Meldungen mit ([Mithören](#mithören)) und stößt die Geräte der betroffenen Konten über den Live-Kanal an ([Live-Kanal](#live-kanal)). Die Einkaufsliste der App ([#238](https://github.com/Murmli/MurmliV2/issues/238), [#240](https://github.com/Murmli/MurmliV2/issues/240), Epic [#210](https://github.com/Murmli/MurmliV2/issues/210), [Einkaufsliste in der App](#einkaufsliste-in-der-app)) ist an den Tab „Liste“ angebunden. Entschieden, noch nicht gebaut: die Live-Verbindung der App ([#127](https://github.com/Murmli/MurmliV2/issues/127)) und die Simulation ([#136](https://github.com/Murmli/MurmliV2/issues/136)). Jeder Punkt entfällt mit seinem Issue.

| Begriff | Im Vertrag | Bedeutung |
| --- | --- | --- |
| Bereich | `scopeId`, Block in `scopes` | Einheit von Sichtbarkeit und Version. Jedes Konto hat einen persönlichen Bereich (etwa mit der Reihenfolge der Kategorien und den Einstellungen des Kontos), jede Einkaufsliste ist ein geteilter Bereich. |
| Datensatz | `recordId`, Eintrag in `records` | abgeglichener Eintrag mit einer ID, die meist auf dem Gerät entsteht |
| Kommando | Eintrag in `commands` | Änderung eines Geräts an genau einem Datensatz: anlegen, Felder setzen oder löschen |
| Warteschlange | – | Kommandos, die auf dem Gerät auf den Server warten |
| Abgleichsrunde | – | eine Anfrage samt dem Einarbeiten ihrer Antwort |
| Version | nur im `token` | Zähler je Bereich, jede übernommene Änderung erhöht ihn |
| Token | `token` | undurchsichtige Zeichenkette mit dem Stand, den das Gerät kennt |
| Vollständiger Stand | `fullState: true` | alle Datensätze eines Bereichs statt nur der Änderungen |
| Löschmarkierung | Eintrag in `deletedRecords` | ID eines gelöschten Datensatzes, die der Server mindestens 45 Tage behält, solange es den Bereich gibt |
| Mitgliedseintrag | Eintrag in `members` | Person in einem geteilten Bereich mit Mitglieds-ID, Name, Rolle und Zustand |
| Hinweis | – | Meldung auf dem Gerät über ein abgelehntes oder aussortiertes Kommando oder einen entfernten Bereich |

## Aufbau

### Kern

Der Kern ist die Bibliothek `Murmli.Backend.Sync` (ohne ASP.NET Core). Er kennt keine Datentypen: Er verwaltet Bereiche, Mitgliedseinträge, Einladungen, Austritte, verarbeitete Kommandos, Löschmarkierungen und die Kennung der Datenbank, wendet Kommandos an, liefert Änderungen, meldet jede festgeschriebene Änderung an die betroffenen Konten (`SyncLiveNotifications`, [Betroffene Konten](#betroffene-konten)) und räumt abgelaufene Löschmarkierungen, Kommando-IDs und Einladungen sowie ehemalige Mitgliedseinträge ohne Verweis auf ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)). Den Endpunkt `POST /v1/sync` samt seiner Rate-Limits (`SyncRateLimiter`) und den Hintergrunddienst des Aufräumens (`SyncCleanupService`) stellt die API (`Murmli.Backend.Api/Sync`, [api.md](api.md#abgleich)), ebenso den Live-Kanal `GET /v1/sync/live` und das Mithören der Meldungen (`LiveListener`, beide in `Murmli.Backend.Api/Live`, [Live-Kanal](#live-kanal)), Abhängigkeiten laufen `Telemetry ← Data ← Sync ← Api ← Api.Host`. Öffentlich ist nur, was die API braucht: die Typen von Anfrage und Antwort (`Protocol`), `SyncProcessor` mit `SyncCaller`, `SyncResponseEncoding` und `SyncOutcome`, der Vertrag der Datentypen (`DataTypes`), der Server als Schreiber (`SyncServerWriter` mit `SyncServerCommand`, `SyncActor` und `SyncServerWriteResult`, [Server als Schreiber](#server-als-schreiber)), die Beiträge zum ersten Abgleich eines Kontos (`ISyncAccountBootstrapContributor`, [Erster Abgleich eines Kontos](#erster-abgleich-eines-kontos)), der Beitrag für das Profil des Kontos (`ISyncAccountNameContributor` mit `SyncAccountName`, [Anzeigename des Kontos](#anzeigename-des-kontos)), das Aufräumen (`SyncCleanupRunner`, `ISyncCleanupContributor`, `SyncCleanupContext`), `SyncAccountLifecycle` mit den Schritten des Abgleichs in der Kontolöschung (`MarkDeletingAsync`, `DeleteOwnedScopesAsync`, `EndMembershipsAsync`, [Kontolöschung](#kontolöschung)), der Vergabe des Anzeigenamens (`EnsureDisplayNameAsync`, [Bereiche und Mitglieder](#bereiche-und-mitglieder)) und seiner Änderung (`ChangeDisplayNameAsync` mit `SyncDisplayNameChange` und `SyncDisplayNameChangeStatus`, [Anzeigename des Kontos](#anzeigename-des-kontos)), Einladungen, Beitritt, das Ende von Mitgliedschaften sowie Angebot und Wechsel des Besitzes (`SyncMembership` mit `SyncInvitationCreation`, `SyncInvitationListing`, `SyncInvitationSummary`, `SyncInvitationPreview`, `SyncMembershipResult` und `SyncMembershipRejection`, [Mitgliedschaft](#mitgliedschaft)), das Mithören der Meldungen (`SyncLiveNotifications` mit `Channel`, `ListenAsync`, `SendProbeAsync` und `TryParse` sowie die Meldungen `SyncLiveMessage`, `SyncLiveNudge`, `SyncLiveAccountGone` und `SyncLiveProbe`, [Mithören](#mithören); das Senden der Meldungen an die betroffenen Konten bleibt intern), `SyncOptions` samt `SyncDataTypeOptions`, `SyncCleanupOptions`, `SyncRateLimitOptions`, `SyncMembershipOptions` und `SyncLiveOptions` sowie `AddSync()`, `AddSyncDataType<T>()`, `AddSyncCleanupContributor<T>()`, `AddSyncAccountBootstrapContributor<T>()` und `AddSyncAccountNameContributor<T>()`; alles andere ist intern. Die Entitäten der Kerntabellen und die Basisklasse `SyncRecord` liegen in `Murmli.Backend.Data/Sync`, ohne `DbSet` am `MurmliDbContext`; der Kern liest und schreibt sie über `context.Set<T>()`.

### Tragende Regel

Abgeglichene Tabellen ändert nur der Kern. Jede Änderung an einem Datensatz, seiner Löschmarkierung oder einem Mitgliedseintrag erhöht die Version ihres Bereichs unter dessen Zeilensperre in derselben Transaktion; was am Kern vorbei schreibt (eigener Code, direktes SQL, Löschweitergabe zwischen Datensätzen), erzeugt Änderungen, die kein Gerät je sieht. Ausnahmen sind das Löschen ganzer Bereiche, mit ihrem Wurzel-Datensatz oder mit dem Konto (Geräte erkennen den fehlenden Bereich über ihr Token), sowie der verarbeiteten Kommandos eines Kontos per `ON DELETE CASCADE` von `identity.users`; ehemalige Mitgliedseinträge eines gelöschten Kontos in fremden Bereichen (aktive beendet die Kontolöschung vorher im Kern) verlieren per `ON DELETE SET NULL` nur die Verbindung zum Konto und behalten ihren Namen ([#131](https://github.com/Murmli/MurmliV2/issues/131), [Kontolöschung](#kontolöschung)). Das Aufräumen entfernt abgelaufene Löschmarkierungen ohne neue Version und hebt dafür in derselben Transaktion die Untergrenze ihres Bereichs an ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)). Jede Einheit, die die Version eines Bereichs erhöht oder einen Bereich löscht, auch mit seinem Wurzel-Datensatz oder in der Kontolöschung, meldet in derselben Transaktion die Konten, die die Änderung betrifft ([Betroffene Konten](#betroffene-konten)); Postgres stellt die Meldung erst mit dem Commit zu, eine zurückgerollte Einheit meldet nichts.

### Verarbeitung einer Anfrage

1. Token lesen; ein unlesbares Token ist kein Fehler.
2. Heads: Eine Anweisung liest den persönlichen Bereich und jeden geteilten Bereich, in dem das Konto einen aktiven Mitgliedseintrag hat (Version, Epoche, Untergrenze), samt Kennung der Datenbank und der Markierung „wird gelöscht“ des Kontos; ist sie gesetzt, endet die Anfrage mit 410 ([Kontolöschung](#kontolöschung)). Sichtbar sind davon der persönliche Bereich und die geteilten, deren Wurzel-Datentyp in `dataTypes` steht ([Bereiche und Mitglieder](#bereiche-und-mitglieder)). Fehlt der persönliche Bereich, legt der Kern ihn in einer eigenen Transaktion an, nur für ein Konto ohne Markierung (`INSERT … SELECT … ON CONFLICT DO NOTHING` auf dem eindeutigen Index je Konto, so entsteht er auch bei gleichzeitigen ersten Abgleichen genau einmal), schreibt in derselben Transaktion, was die Beiträge zum ersten Abgleich vorsehen ([Erster Abgleich eines Kontos](#erster-abgleich-eines-kontos)), und liest die Heads erneut.
3. Ohne Kommandos und mit unverändertem Stand antwortet er mit demselben Token, ohne weitere Anweisung.
4. Jedes Kommando läuft in einer eigenen Transaktion (READ COMMITTED): Die Kommando-ID wird als erste Anweisung für das Konto eingetragen. Das Anlegen eines Wurzel-Datensatzes sperrt danach zuerst den persönlichen Bereich des Kontos und liest unter dieser Sperre mit einer eigenen Anweisung die Markierung „wird gelöscht“ des Kontos (gesetzt: die ganze Anfrage 410) und die Zahl seiner eigenen Bereiche der Art. Dann sperrt der Kern den Bereich des Ziels (`FOR NO KEY UPDATE`); fehlt er beim Anlegen eines Wurzel-Datensatzes, entscheidet die gezählte Zahl über die Grenze eigener Bereiche. Danach prüft der Kern den Zugriff (im persönlichen Bereich über den Besitzer, in geteilten über den Mitgliedseintrag) und die Rolle, wendet die Konfliktregeln an, erhöht bei einer übernommenen Änderung die Version des Bereichs um eins und schreibt Datensatz bzw. Löschmarkierung, die Felder des Servers und das Ergebnis zusammen; davor meldet er in derselben Transaktion die Konten, die den Bereich sehen, mit Konto und Gerät der Anfrage als Absender ([Betroffene Konten](#betroffene-konten)). Das Löschen eines Wurzel-Datensatzes löscht den Bereich mit einer Anweisung, Datensätze, Löschmarkierungen und Mitgliedseinträge folgen per `ON DELETE CASCADE`.
5. Danach liest er in einer Transaktion mit REPEATABLE READ: Heads (fehlt der persönliche Bereich oder ist das Konto markiert, endet die Anfrage mit 410), gezählte Löschmarkierungen, eigene Löschungen und Austritte entfernter Bereiche, Datensätze je Bereich und Datentyp, Mitgliedseinträge geteilter Bereiche, mitgelieferter Stand, neues Token. Die Antwort schreibt er dabei Block für Block in einen Puffer, bei Bedarf mit gzip ([Kompression](#kompression)).

Warum kein Abruf etwas verpasst: Jede Änderung erhöht die Version unter der Sperre ihres Bereichs, und Postgres macht einen Commit sichtbar, bevor es dessen Sperren freigibt. Wer Version 17 sieht, sieht alle Änderungen bis 17. Ein Abruf „geändert seit Zeitpunkt X“ könnte dagegen Änderungen dauerhaft übersehen, weil Transaktionen nicht in der Reihenfolge ihrer Zeitstempel festgeschrieben werden. Transaktionen, Sperren und eigenes SQL im Einzelnen: [database.md](database.md#abgleich).

### Datentypen

Ein Datentyp ist eine Klasse, die von `SyncDataType<TRecord>` erbt (`Murmli.Backend.Sync.DataTypes`); `TRecord` ist seine Entität und erbt von `SyncRecord` (`Id`, `ScopeId`, `Version`). In `Define` nennt er:

- Namen und Art des Bereichs (`Named`) und die Höchstzahl an Datensätzen je Bereich (`MaximumRecordsPerScope`, Pflicht außer bei einem Einzel-Datentyp),
- als Wurzel eines geteilten Bereichs `ScopeRoot(maximumOwnedScopesPerAccount, maximumMembersPerScope)` mit der Höchstzahl eigener Bereiche dieser Art je Konto und der Höchstzahl aktiver Mitglieder je Bereich (mindestens 2, der Besitzer zählt mit), dazu `ScopeLabel(…)` mit einem Ausdruck für die Bezeichnung des Bereichs in der Vorschau einer Einladung (bei Listen `list => list.Name`, [Mitgliedschaft](#mitgliedschaft)); jede geteilte Art hat genau einen Wurzel-Datentyp, der persönliche Bereich keinen,
- als Einzel-Datentyp `SingletonInScope()`: höchstens ein Datensatz je Bereich, seine ID ist die Bereichs-ID (etwa eine Einstellung je Konto im persönlichen Bereich). Die Grenze je Bereich ist fest 1, `Sync:DataTypes:<name>:MaxRecordsPerScope` ist für ihn ein Fehler beim Start. Ein Kommando mit einer anderen ID und jedes `delete` sind `invalid`, auch beim Server als Schreiber, denn eine gelöschte ID käme nie wieder ([Konfliktregeln](#konfliktregeln)); legen zwei Geräte ihn ohne Netz an, wirkt das zweite `create` wie `setFields`. Ein Einzel-Datentyp ist nie zugleich Wurzel (`ScopeRoot`),
- mit `WrittenOnlyByServer()`, dass nur der Server ihn schreibt ([Server als Schreiber](#server-als-schreiber)): Er hat dann nur Felder des Servers (`ServerField`, mindestens eines, weder `Field` noch `Group` noch `CreateOnly`). Jedes Kommando eines Geräts auf ihn (`create`, `setFields`, `delete`) ist `rejected` mit `invalid`; der Server speichert es wie jedes lesbare Kommando, eine Wiederholung bekommt `alreadyProcessed`,
- seine Felder über Ausdrücke auf die Eigenschaften der Entität (`note => note.Title`): `Field` für ein Feld, das seine eigene Gruppe bildet, `Group` für Felder mit gemeinsamem Zeitpunkt der letzten Änderung, `CreateOnly` für Felder, die nur bei `create` gelten (ohne Zeitpunkt; bei einem `create` auf eine vorhandene ID bleiben sie, ein `setFields` mit ihnen ist `invalid`), `ServerField` für Felder, die nur der Server setzt (mit `isSentToDevices: false` nie an Geräte),
- mit `RequiredOnCreate()` die Pflichtfelder bei `create`,
- die Wertart je Feld aus `SyncFieldTypes`: `Text` (optional mit einem Muster als `Regex`, das den ganzen Text prüfen muss, etwa `\A[a-z]{2,3}\z`), `Key` (Schlüssel aus einer festen Menge, nie `null`), `NullableKey`, `KeyList` (Liste verschiedener Schlüssel aus einer festen Menge in der gesendeten Reihenfolge, leer erlaubt, nie `null`, gespeichert als `text[]`), `Decimal`, `Boolean`, `NullableBoolean` (Wahrheitswert oder `null`, Standard beim Anlegen `null`), `Timestamp` (Zeitpunkt) und `MemberReference` (Verweis auf einen Mitgliedseintrag, nur für Felder des Servers; jeder Verweis hält einen ehemaligen Eintrag am Leben, [Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)),
- bei einem Feld des Servers, womit der Server es füllt (`SyncServerFill`): `CommandTimeOnCreate` mit `time` des `create`, `CommandTimeOnApply` mit `time` jeder übernommenen Änderung, auch beim Anlegen, `ActingMemberOnCreate` mit dem Mitgliedseintrag der Person, die anlegt, `ActingMemberOnApply` mit dem Mitgliedseintrag der Person jeder übernommenen Änderung, auch beim Anlegen; im persönlichen Bereich sind Verweise auf Personen `null`. Ohne Füllung setzen es Regeln des Datentyps oder, außer bei Verweisen auf Personen, der Server als Schreiber ([Server als Schreiber](#server-als-schreiber)).

`MinimumRole(kind)` nennt die Rolle, die ein Kommando dieser Art in einem geteilten Bereich mindestens braucht, Standard `member`; eine Rolle, die der Kern nicht kennt, erlaubt nichts. Den Wurzel-Datensatz löscht unabhängig davon nur der Besitzer. `Evaluate` kann ein Kommando ablehnen (`SyncRuleDecision.Reject`) oder ignorieren (`SyncRuleDecision.Ignore`); es läuft, nachdem die gewonnenen Gruppen am Datensatz stehen und bevor der Server seine Felder füllt, nicht beim Löschen eines Wurzel-Datensatzes, und kennt mit `ActingMemberId` den Mitgliedseintrag der handelnden Person (im persönlichen Bereich `null`). Mit `Applied(feld)` erfährt eine Regel, ob das Kommando den Wert des Felds übernommen hat (seine Gruppe hat gewonnen oder, bei einem Schreiben des Servers, das genannte Feld des Servers; beim Anlegen jedes Feld einer Gruppe und jedes Feld, das nur beim Anlegen gilt; nie bei Feldern mit Füllung, die der Server erst nach den Regeln füllt), mit `Original(feld)` den Wert vor dem Kommando (beim Anlegen den Standard des Typs) und mit `ServerTime` die Uhr des Servers. Werte setzt sie direkt an `Record`, auch an Eigenschaften, die die Definition nicht nennt; solche internen Spalten (etwa `checked_arrived_at` der Einkaufsliste) gehen nie an Geräte. Registriert wird ein Datentyp mit `services.AddSyncDataType<T>()`. Beim Start prüft der Kern jede Registrierung, auch gegen das EF-Modell (Entität und Eigenschaften gemappt, gleiche Nullbarkeit, Zeitpunkte nicht nullbar, Füllungen passend zum Typ der Eigenschaft, jeder Fremdschlüssel der Entität auf `sync.member_entries` an einem Feld des Servers mit `MemberReference`, auch einem mit `isSentToDevices: false`), dazu genau eine Wurzel je geteilter Art, dass jede Wurzel `ScopeLabel` aufruft und mindestens 2 Mitglieder je Bereich erlaubt, dass kein anderer Datentyp `ScopeLabel` aufruft, dass kein Einzel-Datentyp zugleich Wurzel ist, dass ein Datentyp mindestens eine Gruppe deklariert (mit `WrittenOnlyByServer()` stattdessen mindestens ein Feld des Servers und weder `Field` noch `Group` noch `CreateOnly`) und dass `MinimumRole(Create)` mindestens die Rolle von `MinimumRole(SetFields)` verlangt (ein `create` auf eine vorhandene ID wirkt wie `setFields`), und bricht den Start bei einem Fehler ab, nie erst eine Anfrage.

### Server als Schreiber

Einzelne Datensätze eines Datentyps, die der Server selbst anlegt, ändert oder löscht, schreibt er mit `SyncServerWriter.WriteAsync` (`Murmli.Backend.Sync.Writing`, scoped) als Kommando des Servers (`SyncServerCommand`): Kommando-ID, Handelnder (`SyncActor`), Art, Bereich, Datentyp, Datensatz, Felder als `JsonElement` und optional eine Bedingung. IDs von Bereich und Datensatz sind wie beim Gerät zufällige UUIDs der Version 4. Das Kommando läuft in einer eigenen Transaktion durch dieselben Schritte wie das eines Geräts ([Konfliktregeln](#konfliktregeln)), mit der Uhr des Servers als `time`; Geräte erfahren die Änderung wie jede andere. Ausnahme sind die Kommandos der Beiträge zum ersten Abgleich eines Kontos: Sie laufen in der Transaktion, die den persönlichen Bereich anlegt, und liefern kein Ergebnis ([Erster Abgleich eines Kontos](#erster-abgleich-eines-kontos)). Auch das Profil des Kontos schreibt der Kern in einer schon laufenden Transaktion ([Anzeigename des Kontos](#anzeigename-des-kontos)).

- `SyncActor.OnBehalfOf(accountId)` schreibt im Namen eines Kontos: Die Kommando-ID gilt für dieses Konto, Verweise auf Personen und `ActingMemberId` der Regeln setzt der Server auf dessen Mitgliedseintrag im Bereich, gleich in welchem Zustand (ohne Eintrag und im persönlichen Bereich `null`). Nur so legt der Server einen Wurzel-Datensatz samt Bereich an; für ein Konto ohne persönlichen Bereich oder mit der Markierung „wird gelöscht“ ist das Anlegen `ignored` mit `targetDeleted`. Nur im Namen des Besitzers löscht der Server einen Wurzel-Datensatz oder übernimmt das Anlegen eines Wurzel-Datensatzes, dessen Bereich schon besteht, als Änderung (Schritt 3), sonst ist das Ergebnis `rejected` mit `noAccess`; die Geräte des Besitzers erfahren das Löschen wie das eines eigenen Geräts (`removedByOwnAccount: true`).
- `SyncActor.System` schreibt ohne Person: Die Kommando-ID gilt für den Besitzer des Bereichs, den der Server in derselben Transaktion liest. Nach einem [Besitzwechsel](#besitzwechsel) ist das der neue Besitzer: Eine Wiederholung findet das Ergebnis von vor dem Wechsel nicht und wirkt ein zweites Mal, deshalb muss jedes Schreiben als `System` wiederholbar sein, ohne zu schaden (beim Entfernen abgehakter Artikel ergibt ein zweites Löschen nur `ignored`). Fehlt der Bereich oder verschwindet er, bevor der Server ihn sperrt, ist das Ergebnis `ignored` mit `targetDeleted`; fehlt er schon beim Lesen des Besitzers, speichert der Server nichts. Beim Anlegen bleiben Verweise auf Personen `null`, beim Ändern bleiben Felder mit den Füllungen `ActingMemberOnApply` und `CommandTimeOnApply` stehen. Regeln sehen dabei `ActingMemberId` `null`. Einen Wurzel-Datensatz legt `System` nie an und löscht ihn nie (`rejected` mit `invalid`).
- Prüfungen der Uhr, der Mitgliedschaft und der Rolle sowie die Rate-Limits entfallen. Felder des Servers ohne Füllung darf er setzen: Sie gelten in Schritt 13 ohne Vergleich der Zeit und reichen allein, damit das Kommando dort übernommen wird. Felder mit Füllung und Verweise auf Personen darf ein Kommando des Servers nicht nennen (`rejected` mit `invalid`).
- Die Bedingung (`Precondition`) prüft der Kern unter der Sperre des Bereichs am vorhandenen Datensatz, bevor er Werte übernimmt; ist sie nicht erfüllt, ist das Ergebnis `ignored` mit `lostToNewer` (Schritt 14). Für einen neuen Datensatz gilt sie nicht, zusammen mit dem Löschen eines Wurzel-Datensatzes ist sie `invalid`.
- `SyncServerWriteResult` trägt `Status`, `Reason` und `Cause` mit den Werten aus [Ergebnisse](#ergebnisse). Kennt der Server die Kommando-ID schon, liefert er das gespeicherte Ergebnis, bei `System` nur, solange der Bereich besteht (danach `ignored` mit `targetDeleted`); wer nach einer Störung wiederholt, nimmt deshalb dieselbe Kommando-ID. Was der Server vor der Verarbeitung als ungültig erkennt, ist `rejected` mit `invalid` und wird nicht gespeichert: unbekannter Datentyp, unbekannte Art, ein Handelnder weder `System` noch `OnBehalfOf`, IDs von Bereich oder Datensatz keine UUID v4, die ID eines Wurzel- oder Einzel-Datensatzes ungleich oder die eines anderen Datensatzes gleich der Bereichs-ID, das Löschen eines Einzel-Datensatzes, Felder, die nicht passen, Anlegen oder Löschen eines Wurzel-Datensatzes als `System` und eine Bedingung beim Löschen eines Wurzel-Datensatzes. Ein `invalid` erst in der Verarbeitung, etwa weil der Datentyp nicht zur Art des Bereichs passt (Schritt 7), speichert der Server wie bei einem Gerät. Wird das Konto während des Schreibens gelöscht, ist das Ergebnis `ignored` mit `targetDeleted`, nie eine Exception. Wirft eine Regel oder die Bedingung, ist es `failed`, nichts ist gespeichert, und der Server loggt `SyncCommandFailed` ([telemetry.md](telemetry.md#abgleich)). Eine Störung der Datenbank, auch eine Sperre über `Sync:LockTimeout` hinaus, und ein Abbruch kommen als Exception beim Aufrufer an.

### Erster Abgleich eines Kontos

Was jedes neue Konto beim ersten Abgleich bekommen soll, etwa die erste Einkaufsliste, hängt ein Datentyp mit einer Klasse ein, die `ISyncAccountBootstrapContributor` (`Murmli.Backend.Sync.Accounts`) umsetzt und mit `services.AddSyncAccountBootstrapContributor<T>()` registriert ist (scoped). `CreateCommands(accountId)` liefert Kommandos des Servers mit festen IDs. Der Kern holt sie einmal, bevor er den persönlichen Bereich anlegt, und schreibt sie in derselben Transaktion wie diesen über den Server als Schreiber ([Server als Schreiber](#server-als-schreiber)). Ergebnisse liefert das Schreiben dort nicht: Ein Kommando, das der Server schon vor der Verarbeitung als ungültig erkennt, ist ein Fehler im Code und wirft eine `InvalidOperationException`. Jedes andere Ergebnis außer `applied` (etwa `invalid`, weil der Datentyp nicht zur Art des Bereichs passt, `noAccess` oder `limitExceeded`, [Konfliktregeln](#konfliktregeln)) speichert der Kern wie sonst, ohne dass der Beitrag davon erfährt; das Konto bekommt den Datensatz dann nie. Jede Exception rollt die ganze Transaktion zurück. Eine vorübergehende Störung wiederholt die Execution Strategy noch in derselben Anfrage mit denselben Kommandos; bleibt die Störung, antwortet der Abgleich wie bei jeder Störung beim Anlegen des persönlichen Bereichs mit 503. Wird das Konto gerade gelöscht, antwortet er mit 410, jede andere Exception lässt die Anfrage scheitern. Nach 503 und nach einem Fehler im Code versucht der nächste Abgleich beides wieder. Weil alles in einer Transaktion läuft, schreiben die Kommandos nur in den persönlichen Bereich und in Bereiche, die sie selbst anlegen. Entsteht der persönliche Bereich nicht, weil es ihn schon gibt (auch bei gleichzeitigen ersten Abgleichen und bei der Wiederholung nach einem unklaren Commit), schreibt der Kern sie nicht. Konten, deren persönlicher Bereich vor einem Beitrag entstanden ist, bekommen von ihm deshalb nie etwas; ein Beitrag, den auch sie brauchen, braucht einen eigenen Weg.

Ausnahme ist das Profil des Kontos (`accountProfile`, [Anzeigename des Kontos](#anzeigename-des-kontos)): Es kommt von keinem Beitrag, denn die Kommandos der Beiträge entstehen vor der Transaktion und kennen den Namen nicht. Der Kern schreibt es selbst in derselben Transaktion, nach den Kommandos der Beiträge, über den einen `ISyncAccountNameContributor`, mit Namen und Bestätigung, die er nach dem Anlegen des persönlichen Bereichs mit einer eigenen Anweisung aus `identity.users` liest. Das Ergebnis bleibt wie bei den Beiträgen ohne Folgen. Ein Konto ohne Namen bekommt hier kein Profil, sondern erst mit der Vergabe seines Namens; über die API kommt das nicht vor, weil `UserTelemetryMiddleware` den Namen vor jedem Endpunkt vergibt ([authentication.md](authentication.md#datenmodell)).

### Kern der App

Der Kern der App liegt in `src/app/lib/app/core/sync/` und kennt wie der des Servers keine Datentypen. Einstieg ist `SyncCore` über `syncCoreProvider`: `write` für Änderungen (auch gehalten), `withdraw` zum Zurücknehmen gehaltener Kommandos ([Halten und Zurücknehmen](#halten-und-zurücknehmen)), `runRound` für eine Runde, dazu `watchFirstSyncCompleted`, `watchNotices` (für die Oberfläche `syncNoticesProvider`), `dismissNotice` und `dismissRemovedScopeNotice` (den Hinweis auf einen entfernten Bereich über dessen ID), `watchMembers`, `watchHasPendingCommands`, `pendingCommandCount`, `pollInterval`, `discardToken`, `heldCommandsRemaining`, `hasReleasedHeldCommands` und `releaseHeldCommands` für die Steuerung und der Strom `commandsQueued` nach jedem Schreiben mit Kommando (mit der Haltezeit des Schreibens, `null` ohne). `runRound` ruft nur `SyncScheduler` auf ([Steuerung der Runden](#steuerung-der-runden)). `main.dart` liest `syncCoreProvider` und danach `syncSchedulerProvider` beim Start direkt nach `restore()` der Anmeldung, damit die Bindung an das Konto ([Konto der App](#konto-der-app)) und die Runden von Anfang an laufen; vorher läse der Kern „kein Konto“ und löschte die Daten eines angemeldeten Nutzers. Eingetragen sind die Einstellungen des Kontos ([Einstellungen in der App](#einstellungen-in-der-app)) und die drei Datentypen der Einkaufsliste `shoppingList`, `shoppingListItem` und `shoppingCategoryOrder` ([Einkaufsliste in der App](#einkaufsliste-in-der-app)). Kommen Datensätze eines Datentyps, den die App nicht eingetragen hat, überspringt der Kern sie still (kein Log, keine Meldung an Sentry, anders als der übersprungene unlesbare Datensatz in [Telemetrie der App](#telemetrie-der-app)), schreibt aber für jeden Block weiter die Zeilen von `sync_scopes` und `sync_members`; ein entfernter fremder Bereich (`removedByOwnAccount: false`) hinterlässt wie immer einen Hinweis `removedScope`. Die Daten liegen in der lokalen Datenbank der App ([app.md](app.md#lokale-datenbank)), Zeiten kommen aus `appClockProvider`, IDs aus `newUuid()`.

Anfrage und Antwort sind eigene Modelle mit dart_mappable in `src/app/lib/app/core/sync/protocol/`, ohne erzeugten API-Client. dart_mappable wandelt unpassende einfache Werte still um (etwa `"yes"` zu `false`, `42` zu `"42"`), deshalb trägt jedes Feld des Rahmens den Hook `StrictJsonType`; ein falscher Typ macht die Antwort unlesbar. `fields` eines Datensatzes bleibt untypisiert, damit nur dieser Datensatz übersprungen wird. Geschlossene Mengen (`status` samt `accepted`, `state` eines Mitglieds samt `former`) sind Enums ohne Rückfall, ein unbekannter Wert macht die Antwort unlesbar; ein unbekannter `reason` wird zu `invalid`, `role` bleibt Text. Die Vorgaben liest `SyncServerSettings` von Hand, jede für sich.

#### Lokale Tabellen

| Tabelle (`tables/sync_tables.dart`) | Inhalt |
| --- | --- |
| `sync_commands` | Warteschlange in der Reihenfolge der Entstehung (`sequence`), je Kommando Felder als JSON, `time` und die Fehlversuche (`failedAttempts`, `firstFailedAt`) |
| `sync_states` | genau eine Zeile (`id = 1`): Konto, Geräte-ID, Token, Zeitpunkt des letzten Kommandos, Abweichung der Uhr, Vorgaben des Servers, `localStateGeneration` und `firstSyncCompleted` |
| `sync_scopes` | bekannte Bereiche mit ihrer Art |
| `sync_members` | Mitgliedseinträge je Bereich |
| `sync_notices` | Hinweise: `rejectedCommand`, `parkedCommand`, `removedScope` |

`localStateGeneration` steigt mit jedem Löschen der lokalen Daten und jedem Verwerfen des Tokens; eine Antwort wendet der Kern nur an, wenn Token und Zähler noch die der Anfrage sind ([Antwort](#antwort)). Die Datensätze der Datentypen liegen in deren eigenen Tabellen. Hinweise tragen die Uhr des Geräts ([Entscheidungen](#entscheidungen)) und verschwinden nach 30 Tagen mit der nächsten angewendeten Antwort; der Hinweis zu einem entfernten Bereich trägt den Namen aus `scopeLabel` seines Wurzel-Datentyps.

#### Schreiben

Abgeglichene Tabellen der App ändert nur der Kern: beim Einarbeiten von Antworten und in `SyncCore.write`. Ein Repository schreibt deshalb nur über `write`, das die Änderung an den lokalen Daten und das Kommando in einer Transaktion speichert, beides oder nichts. `create`, `setFields` und `delete` der `SyncWriteTransaction` prüfen zuerst die Grenzen des Datentyps (`checkLimits`, sonst `SyncLimitExceededException` ohne Änderung), wenden das Kommando über den Datentyp lokal an (das `delete` eines Wurzel-Datensatzes entfernt den Bereich) und reihen es mit der korrigierten Uhr ein ([Zeit](#zeit)). `personalScopeId` nennt die ID des persönlichen Bereichs (die Zeile in `sync_scopes` mit der Art `personal`) und wirft `SyncNotReadyException`, solange der Server ihn nicht geschickt hat. Vor dem ersten abgeschlossenen Abgleich des angemeldeten Kontos wirft `write` eine `SyncNotReadyException`; so entsteht kein Kommando vor dem persönlichen Bereich. `watchFirstSyncCompleted` meldet, ob dieser Abgleich für das erwartete Konto abgeschlossen ist, damit die Oberfläche Daten erst danach zeigt.

#### Halten und Zurücknehmen

Damit der Server keine Kommandos bekommt, die ein „Rückgängig“ gleich wieder zurücknimmt, kann `write(…, hold:)` die Kommandos des Schreibens zurückhalten. Lokal wirkt das Schreiben sofort, nur die Runden lassen die gehaltenen Kommandos aus. Alle gehaltenen Kommandos teilen sich ein Ende: Jedes gehaltene Schreiben schiebt es auf mindestens jetzt plus seine Haltezeit (Uhr aus `appClockProvider`), ebenso `extendHold(hold)` ohne Schreiben (etwa wenn das Zurücknehmen eines Abhakens die Zeit der übrigen wartenden Artikel neu startet; ohne gehaltene Kommandos tut es nichts, und wie ein gehaltenes Schreiben meldet es `commandsQueued`, damit die Steuerung die Runde verschiebt), sodass sie gemeinsam freikommen, wie die gemeinsam wandernden abgehakten Artikel und die gesammelten Löschungen der Snackbar. Spätere Kommandos an einen Datensatz mit gehaltenem Kommando warten hinter ihm, damit die Kommandos eines Datensatzes in ihrer Reihenfolge beim Server ankommen; Kommandos anderer Datensätze gehen normal. Gehalten wird nur im Speicher, ohne Änderung des Schemas: Nach einem Neustart ist nichts mehr gehalten, das „Rückgängig“ der Oberfläche ist dann ohnehin vorbei.

`withdraw(commandIds, restoreLocal)` nimmt gehaltene Kommandos in einer Transaktion zurück: Es gelingt nur, wenn jedes noch in der Warteschlange steht, keine Anfrage eines davon getragen hat und kein späteres Kommando denselben Datensatz trifft. Dann löscht es die Kommandos und ruft `restoreLocal` auf, das über `SyncLocalRestore.restoreRecord` (`writeServerRecord` des Datentyps, ohne Kommando) die lokalen Werte von vorher zurückschreibt; die App speichert keinen Stand des Servers, deshalb bringt der Aufrufer diese Werte mit (die Einkaufsliste liest sie im Schreiben selbst, [Einkaufsliste in der App](#einkaufsliste-in-der-app)). Sonst ändert es nichts, gibt `false` zurück, und der Aufrufer nimmt den Weg ohne Zurücknehmen (ein neues Kommando). Die Kommandos einer Anfrage nimmt der Kern in derselben Transaktion, die sie liest, aus der Menge der zurücknehmbaren; da Transaktionen von drift nacheinander laufen, findet ein Zurücknehmen sie entweder noch vor der Anfrage und löscht sie, oder es findet sie schon unterwegs und scheitert, auch wenn sie nach `accepted` oder `failed` in der Warteschlange bleiben. Ein Wechsel des Kontos vergisst alle gehaltenen Kommandos. Gehaltene Kommandos, die ohne Anfrage die Warteschlange verlassen (mit einem entfernten Bereich, aussortiert), vergisst der Kern in der Transaktion, die die Antwort einarbeitet oder die nächste Anfrage plant.

#### Abgleichsrunde der App

Eine Runde liest Zustand und Kommandos in einer Transaktion, lässt gehaltene Kommandos bis zum Ende ihrer Haltezeit aus ([Halten und Zurücknehmen](#halten-und-zurücknehmen)) und nimmt die übrigen der Reihe nach, solange es höchstens `maxCommandsPerRequest` sind und der UTF-8-Body höchstens `maxRequestBytes` groß ist; ohne Vorgabe des Servers gelten 500 und 1.000.000 Byte. Vorgaben aus `settings` und aus dem Problem 413 `request-too-large` übernimmt der Kern einzeln; fehlt eine, ist sie keine ganze Zahl oder unplausibel (`maxCommandsPerRequest` oder `pollIntervalSeconds` unter 1, `maxRequestBytes` unter 65.536), behält er den bisherigen Wert. Passt schon das erste Kommando allein nicht, sortiert sie es aus und plant neu. Die Antwort prüft sie auf ihren Rahmen ([Antwort](#antwort)), eine unlesbare Antwort mit 200 meldet sie an Sentry ([Telemetrie der App](#telemetrie-der-app)), und arbeitet sie in einer Transaktion ein; jeden Datensatz schreibt `writeServerRecord` in einer verschachtelten Transaktion (Savepoint); wirft der Datentyp dabei eine `Exception` (nicht nur die `FormatException` eines unlesbaren Datensatzes), rollt der Kern nur diesen Savepoint zurück, überspringt den Datensatz, loggt Datentyp und ID (ohne Feldwerte) und meldet ihn an Sentry, der Rest der Antwort samt Token gilt. Scheitert das Einarbeiten dreimal nacheinander, verwirft der Kern sein Token und meldet es an Sentry. Andere Status als 200 liest der Kern selbst, nur eine 401 lässt er als `DioException` durch die Interceptors von `apiClientProvider` laufen, damit `AccessTokenInterceptor` das JWT erneuert und den Request einmal wiederholt; scheitert auch die Wiederholung, endet die Runde mit `failed`, ohne Fehlerdialog (`unreportedFailureKey`). Aufrufe von `runRound` während einer laufenden Runde teilen sich genau eine Folgerunde, Runden überlappen nie.

Ergebnis ist ein `SyncRoundOutcome` für die [Steuerung der Runden](#steuerung-der-runden):

| Ergebnis | Wann |
| --- | --- |
| `completed(runAgainImmediately)` | lesbare Antwort angewendet oder als veraltet verworfen, außerdem nach 413 `request-too-large` (dann mit `runAgainImmediately`); sonst `runAgainImmediately` nach den Regeln der [Antwort](#antwort). Auch 410 `account-gone` und 413 `request-too-large` gelten nur, wenn Token und `localStateGeneration` noch die der Anfrage sind; sonst ändern sie nichts und die Runde endet ohne `runAgainImmediately` |
| `notSignedIn` | kein Konto, nicht das erwartete Konto oder keine Geräte-ID |
| `retryAfter(delay)` | 429 `rate-limited` oder 503 `service-unavailable` mit `Retry-After` ab 1 Sekunde |
| `accountGone` | 410 `account-gone`, die lokalen Daten sind schon gelöscht; danach beendet der Kern die Sitzung auf dem Gerät (`signOutLocally`), sofern noch das Konto der Anfrage angemeldet ist, damit die Anmeldung erscheint (die Sitzungen bei `auth` hat die Kontolöschung schon beendet) |
| `appVersionUnsupported` | 403 `app-version-unsupported` |
| `failed` | alles andere ([Fehler der ganzen Anfrage](#fehler-der-ganzen-anfrage)), auch die 401 der Anmeldung und jeder Fehler in der Runde selbst; `runRound` endet nie mit einem Fehler, ein `Error` (keine `Exception`) geht zusätzlich an Sentry |

Nach 413 `request-too-large` mit mehreren Kommandos übernimmt der Kern die Grenzen aus dem Problem und sendet halb so viele Kommandos, bis wieder eine lesbare Antwort ankommt; die Halbierung hält er nur im Speicher.

#### Aussortieren

Ein Kommando wird aussortiert, wenn es fünfmal `failed` bekommen hat und das erste Mal mindestens eine Stunde zurückliegt oder wenn es allein zu groß ist (413 mit nur diesem Kommando oder allein über `maxRequestBytes`). In derselben Transaktion verlässt es die Warteschlange, ein Hinweis `parkedCommand` entsteht, und das Token wird verworfen; die nächste Runde holt den vollständigen Stand und nimmt die lokale Wirkung des Kommandos so zurück, auch wenn die App gleich danach endet. Nach dem Commit meldet der Kern es per `CrashReporter.reportProblem` an Sentry, nur mit Datentyp, Art und Grund.

#### Konto der App

`syncCoreProvider` bindet die lokalen Daten an `signedInAccountProvider`. Ein angemeldetes Konto übernimmt die Daten, die schon ihm gehören; gehören sie einem anderen Konto oder keinem, obwohl Daten des Abgleichs da sind (Token, Kommandos, Bereiche oder Hinweise), löscht der Kern sie vorher. Die Tabellen der Datentypen zählen dafür nicht, auch nicht die vier der Einkaufsliste. Abmelden (auch nach abgelaufener Sitzung), der Start ohne Anmeldung, ein Wechsel des Kontos und 410 `account-gone` löschen alle lokalen Daten: jede Tabelle der lokalen Datenbank (`allTables`, auch die nur lokalen wie `account_settings_reconciliations`) samt Warteschlange, Token, Hinweisen, Geräte-ID und den Datensätzen aller Datentypen (ein angemeldetes Konto bekommt eine neue Geräte-ID); einen zweiten Weg zum Löschen gibt es nicht. Von `sync_states` bleibt nur `localStateGeneration`, um eins erhöht, und die Grenzen im Speicher fallen zurück. Der Kern wartet dafür nicht auf eine laufende Runde: Deren Antwort passt danach nicht mehr zu Token und Zähler und wird verworfen. Umgekehrt wartet eine Runde vor dem Lesen von Zustand und Kommandos auf einen begonnenen Wechsel des Kontos, damit sie nie die Warteschlange des vorigen Kontos unter dem neuen sendet. Zusätzlich merkt sich der Kern beim Aufruf von `adoptAccount` das erwartete Konto im Speicher: Solange das gespeicherte Konto ein anderes ist (etwa weil das Löschen beim Wechsel gescheitert ist), endet jede Runde mit `notSignedIn` und `write` wirft `SyncNotReadyException`.

#### Steuerung der Runden

`SyncScheduler` (`syncSchedulerProvider`, `src/app/lib/app/core/sync/sync_scheduler.dart`) ist der einzige Aufrufer von `runRound`. Eine Runde startet:

| Auslöser | Wann |
| --- | --- |
| Anmeldung | nach der Anmeldung und beim Start der App mit bestehender Anmeldung, sobald `signedInAccountProvider` das Konto kennt. Bei einer neuen Anmeldung setzt er es erst nach dem Abruf von `/v1/users/me`, der das Konto beim ersten Mal anlegt; käme die Runde vorher, sähe die Antwort aus wie die für ein gelöschtes Konto. Die Runde wartet außerdem auf den begonnenen Wechsel des Kontos im Kern |
| Vordergrund | beim Wechsel in den Vordergrund (`appForegroundProvider`, [app.md](app.md#lebenszyklus-und-netz)) |
| Schreiben | 300 ms nach dem letzten Ereignis von `commandsQueued`; jedes weitere Schreiben in dieser Zeit verschiebt die Runde, damit schnelle Aktionen in eine Anfrage gehen |
| Haltezeit | am Ende der gemeinsamen Haltezeit gehaltener Kommandos (`heldCommandsRemaining`); ein weiteres gehaltenes Schreiben schiebt die Runde mit, eine wartende Runde nach einem Schreiben ohne Haltezeit bleibt, nach ihr wartet die nächste Runde bis zum Ende der Haltezeit, wenn das vor dem Abruf liegt |
| Netz | wenn `networkAvailableProvider` von „kein Netz“ zu „Netz“ wechselt ([app.md](app.md#lebenszyklus-und-netz)) |
| Abruf | `pollIntervalSeconds` aus den gespeicherten Vorgaben nach einer abgeschlossenen Runde, ohne Vorgabe nach 60 s, nur im Vordergrund |
| Anforderung | `syncNow` für andere Teile der App: Herunterziehen der geöffneten Einkaufsliste (`ShoppingListScreen`, [app.md](app.md#einkaufsliste)), später etwa nach einem Beitritt ([#143](https://github.com/Murmli/MurmliV2/issues/143)); der Future endet nach der angestoßenen Runde |

Aktualisieren von Hand gibt es nur als Herunterziehen der geöffneten Einkaufsliste über `syncNow` (die frühere Entscheidung aus 127b ohne Aktualisieren von Hand ist aufgehoben). Es läuft immer nur eine Folge von Runden, und höchstens ein Zeitgeber für die nächste Runde wartet. Auslöser während einer Runde ergeben genau eine Folgerunde direkt danach, ein Schreiben nur nach einer abgeschlossenen Runde und keiner während einer Wartezeit vom Server.

| Ergebnis | Nächste Runde |
| --- | --- |
| `completed(runAgainImmediately: true)` | sofort (`hasMore` oder die Runde hat Kommandos entfernt und weitere, nicht gehaltene warten, [Antwort](#antwort)) |
| `completed(runAgainImmediately: false)` | mit dem Abruf, am Ende einer früheren Haltezeit dann; endete die gemeinsame Haltezeit während der Runde und wartet eines ihrer Kommandos noch auf eine Anfrage (`hasReleasedHeldCommands`), 300 ms nach der Runde; ein Kommando, das nur `accepted` oder `failed` bekommt, wartet so bis zum nächsten Abruf, statt Runden ohne Pause auszulösen |
| `failed` | nach einer zufälligen Zeit zwischen null und dem Abstand aus der Folge 1, 2, 5, 10, 30, 60 s, danach bleibt es bei 60 s; eine abgeschlossene Runde und die Anmeldung setzen die Folge zurück. Ein Schreiben wartet den Abstand ab, `syncNow`, das zurückkehrende Netz und der Vordergrund starten sofort eine Runde |
| `retryAfter(delay)` | genau nach `delay`, auch über den Hintergrund hinweg (die Steuerung merkt sich das Ende der Wartezeit); Schreiben, Netz, Vordergrund und `syncNow` warten (`syncNow` endet dann sofort ohne Runde) |
| `notSignedIn`, `accountGone`, `appVersionUnsupported` | keine, auch nicht nach Schreiben, bis zur nächsten Anmeldung; nur `syncNow` startet eine Runde |

Im Hintergrund startet die Steuerung keinen Zeitgeber, ein wartender endet. Beim Wechsel in den Hintergrund gibt sie alle gehaltenen Kommandos frei (`releaseHeldCommands`); läuft eine Runde, folgt ihr deshalb eine weitere. Läuft keine Runde und warten noch Kommandos, startet sie eine letzte, soweit das Betriebssystem die App laufen lässt; eine Folge, die schon läuft, läuft zu Ende. Zurück im Vordergrund startet sie sofort eine Runde, während einer Wartezeit vom Server erst an deren Ende. Ohne geöffnete App gilt der Stand vom letzten Öffnen.

Der gemeldete Netzstatus ist nur ein Hinweis, um schneller zu reagieren: Ohne Netz laufen Abruf und Wiederholungen weiter, maßgeblich bleibt, ob die Anfrage gelingt.

Abmelden hält alle Zeitgeber an und bricht eine laufende Anfrage an `/v1/sync` ab (`SyncCore.adoptAccount(null)`), bevor der Kern die lokalen Daten löscht; eine Antwort, die trotzdem ankommt, verwirft der Kern ([Konto der App](#konto-der-app)). Ein Wechsel des Kontos ohne Abmelden bricht die Anfrage nicht ab. Jede Anfrage endet spätestens nach 60 s mit `failed` (`CancelToken` des Kerns, [app.md](app.md#entscheidungen)), eine hängende Anfrage blockiert so keine weitere Runde. Die Streuung kommt aus `syncRandomProvider`, Zeitpunkte aus `appClockProvider`.

Den Zustand stellt `activity` (`ValueListenable<SyncActivity>`) für die Fehlersuche bereit; die App zeigt ihn nicht an, einen Hinweis „Offline“ oder „Änderungen warten“ gibt es nicht. Werte: `syncing`, `idle`, `backingOff` (Abstand nach Fehlschlägen), `waitingForServer`, `waitingForNetwork`, `paused` (Hintergrund) und `stopped` (ohne Anmeldung, nach `accountGone` oder `appVersionUnsupported`). Entschieden, noch nicht gebaut: die Live-Verbindung als weiterer Auslöser ([#127](https://github.com/Murmli/MurmliV2/issues/127)); entfällt mit dem Issue.

#### Telemetrie der App

Nach jeder Runde schreibt `SyncCore` genau einen Logeintrag über Talker (Info), auch ohne Request (`notSignedIn`) und nach einem Fehler in der Runde:

```text
Sync round completed in 1250 ms with 3 sent commands, results: applied 2, rejected 1, trace id 4bf92f3577b34da6a3ce929d0e0e4736
```

Nach `Sync round` steht das Ergebnis mit seinem Namen aus `SyncRoundOutcome` ([Abgleichsrunde der App](#abgleichsrunde-der-app)). Die Dauer misst `appClockProvider` ab dem Lesen der Warteschlange (nach dem Warten auf einen Kontowechsel), die Ergebnisse zählen die Status der lesbaren Antwort in der Reihenfolge von `SyncResultStatus` (`none` ohne lesbare Antwort), die Trace-ID ist die des letzten Requests der Runde (nach einer 401 die der Wiederholung, `none` ohne Request). `in <n> ms` und `trace id` folgen der Logzeile, die `ApiTraceInterceptor` zusätzlich für jeden Request samt Status schreibt ([app.md](app.md#api-zugriff)); strukturierte Properties wie beim Server gibt es in der App nicht. Inhalte, Anzeigenamen, Tokens und IDs stehen nie im Eintrag, die eigene Warnung zu einem übersprungenen Datensatz nennt Datentyp und ID. Jede Anfrage trägt wie jeder Request an die API einen `traceparent` sowie `pendingCommandCount` (alle wartenden Kommandos, auch die nicht mitgesendeten und die gehaltenen) und `oldestPendingCommandAgeSeconds` (ebenso über alle wartenden Kommandos, ohne wartende Kommandos weggelassen, [Anfrage](#anfrage)).

An Sentry meldet der Kern per `CrashReporter.reportProblem` nur, was auf einen Fehler in App oder Protokoll hindeutet, immer mit festem Text ohne Inhalte und IDs:

| Meldung | Wann |
| --- | --- |
| `Received an unreadable sync response` | Antwort mit 200, die sich nicht lesen lässt oder deren Rahmen nicht zu den gesendeten Kommandos passt, bei jeder solchen Runde |
| `Skipped a sync record of <Datentyp>` | je übersprungenem Datensatz ([Abgleichsrunde der App](#abgleichsrunde-der-app)) |
| `Parked a sync command: <Datentyp> <Art> (<Grund>)` | je aussortiertem Kommando ([Aussortieren](#aussortieren)) |
| `Applying a sync response failed repeatedly` | das Einarbeiten ist dreimal nacheinander gescheitert, das Token ist verworfen |
| `A sync round failed unexpectedly` | ein `Error` (keine `Exception`) in der Runde |

Nie an Sentry, weil erwartbar: fehlendes Netz, die Zeitgrenze von 60 s, Abbruch beim Abmelden, 401, 429, 503 und jeder andere Status als 200, auch mit unlesbarem Body (etwa die HTML-Seite eines Gateways bei 502). Sie zeigen nur die Logeinträge.

#### Datentyp in der App anbinden

1. Klasse, die `SyncDataType` umsetzt: Name wie am Server, `rootScopeKind` für den Wurzel-Datentyp eines geteilten Bereichs, `checkLimits` mit denselben Grenzen wie am Server (Schlüssel aus festen Mengen nur, soweit die App sie nicht unverändert vom Server übernimmt) und die Methoden, mit denen der Kern Datensätze schreibt und löscht. `writeServerRecord` ignoriert unbekannte Felder und Werte und wirft für einen unlesbaren Datensatz eine `FormatException`. `updateRecordIfPresent` und `deleteRecord` filtern nach Bereich und ID: Ein Eintrag in `deletedRecords` oder ein Kommando trifft nur den Datensatz mit dieser ID in seinem Bereich. `createRecordIfMissing` und `updateRecordIfPresent` bekommen `time` des Kommandos für Felder, die der Server daraus füllt (etwa `createdAt` und `changedAt`), damit die lokale Wirkung seinem Ergebnis entspricht. Einen vollständigen Stand schreibt der Kern Datensatz für Datensatz über `writeServerRecord` und löscht danach per `deleteScopeRecords` mit `keptRecordIds` nur die Datensätze des Bereichs, die nicht darin stehen (auch übersprungene); `writeServerRecord` ändert einen vorhandenen Datensatz deshalb an Ort und Stelle (Upsert, kein Löschen und Neuanlegen), damit lokale Daten mit Fremdschlüssel darauf bleiben.
2. In `syncDataTypesProvider` eintragen.
3. Tabellen in `AppDatabase` mit neuer Schema-Version und Step der Migration ([app.md](app.md#schema-versionen)).
4. Ein Repository, das nur über `SyncCore.write` schreibt ([Schreiben](#schreiben)). Vorlage sind die [Einstellungen in der App](#einstellungen-in-der-app). Ein Einzel-Datentyp ([Datentypen](#datentypen)) schreibt mit `personalScopeId` der Transaktion als Bereichs- und Datensatz-ID, `createRecordIfMissing` wirkt wie am Server auf einen vorhandenen Datensatz wie `setFields` (nur die gesendeten Gruppen), gelöscht wird er nie (Vorlage `AccountSettingsDataType` mit einer Gruppe je Einstellung). Für Datentypen eines geteilten Bereichs ist die Einkaufsliste die Vorlage (Wurzel-Datensatz `shoppingList` mit den Artikeln `shoppingListItem` im selben Bereich, [Einkaufsliste in der App](#einkaufsliste-in-der-app)).

Tests des Kerns laufen mit `SyncTestHarness` und `FakeSyncServer` (`src/app/test/app/core/sync/sync_test_setup.dart`) gegen eine Datenbank im Speicher und künstliche Datentypen wie am Server (`testNote`, `testBoard`, `testCard`), deren Tabellen nur der Testcode anlegt. Der Harness meldet sich wie ein Nutzer per E-Mail an (`signIn`), damit `AccessTokenInterceptor` Requests durchlässt, und ersetzt `appForegroundProvider` (Vordergrund), `networkAvailableProvider` (Netz) und `syncRandomProvider` (`FixedRandom`). Tests der Steuerung (`sync_scheduler_test.dart`) laufen in `fakeAsync` mit `SyncTestHarness.start(clock: async.getClock(…))`, damit Uhr und Zeitgeber derselben gestellten Zeit folgen.

### Datentyp anbinden

Vorlage ist die [Einkaufsliste](#einkaufsliste).

1. Entität in `Murmli.Backend.Data/<Bereich>/`, abgeleitet von `SyncRecord`, ohne `required`-Member (der Kern legt Datensätze mit `new()` an), mit einer `IEntityTypeConfiguration` (Vorlage: `ShoppingListItem` und `ShoppingListItemConfiguration`): `ToTable(name, schema)`, danach `MapSyncRecord(name)` für `id` (mit `ValueGeneratedNever()`), `scope_id` mit Fremdschlüssel `ON DELETE CASCADE` auf `sync.scopes` und `version` mit Index `(scope_id, version)`; je Feldgruppe `<gruppe>_changed_at`, Spalten in snake_case wie die Feldnamen im Vertrag. Verweise auf Personen als `<feld>_member_id` (etwa `changed_by_member_id` für `changedBy`) vom Typ `uuid NULL` (`Guid?`) mit Fremdschlüssel ohne Löschweitergabe auf `sync.member_entries` (in EF `DeleteBehavior.ClientNoAction`) und einem partiellen Index `WHERE … IS NOT NULL`, in der Definition als `ServerField` mit `MemberReference` (sonst startet die API nicht, [Datentypen](#datentypen)); die Tabelle eines Wurzel- oder Einzel-Datentyps zusätzlich mit `CHECK (scope_id = id)` (`HasCheckConstraint`, Vorlage `ShoppingListConfiguration`). Interne Spalten, die nur Regeln setzen (etwa `checked_arrived_at`), sind Eigenschaften ohne Feld in der Definition. Kein `DbSet`. Migration erzeugen ([AGENTS.md](../src/backend/AGENTS.md#datenbank)).
2. Datentyp-Klasse im Ordner des Bereichs in `Murmli.Backend.Api`, intern, mit `Define` und bei Bedarf `Evaluate` (Vorlage: `ShoppingListType`, `ShoppingListItemType`); ein Wurzel-Datentyp ruft `ScopeRoot(maximumOwnedScopesPerAccount, maximumMembersPerScope)` und `ScopeLabel(…)` auf ([Datentypen](#datentypen)); Konstanten heißen `DataTypeName` und `ScopeKindName`, denn `Name` und `ScopeKind` verdeckten die Eigenschaften von `SyncDataType`. `AddSyncDataType<T>()` in `AddApi()`.
3. Feste Schlüssel als `Key`, `NullableKey` oder `KeyList` aus einer statischen Klasse (Vorlage `ShoppingCatalog`), die eine Datei unter `src/sync-cases/<bereich>/` spiegelt (etwa `shopping/catalog.json`, `account/settings.json`), damit App und Server dieselben lesen; ein Test nimmt jeden Schlüssel der Datei an.
4. Bei Bedarf ein Beitrag zum ersten Abgleich ([Erster Abgleich eines Kontos](#erster-abgleich-eines-kontos), Vorlage `FirstShoppingListContributor`), ein Beitrag zum Aufräumen mit eigenem `Name` ([Beiträge der Datentypen](#beiträge-der-datentypen), Vorlage `CheckedItemsCleanupContributor`) und eigene Optionen (Vorlage `ShoppingListOptions`).
5. Felder, Gruppen, Regeln und Grenzen in diesem Dokument beschreiben, wie bei der [Einkaufsliste](#einkaufsliste).
6. Fälle zu den Regeln des Datentyps in Unterordnern je Thema unter `src/sync-cases/<bereich>/` ([Fallsammlung](#fallsammlung)); einen neuen Ordner zusätzlich in `CaseAreas` von `SyncEndpointsCaseCollectionTests` aufnehmen (derzeit `account`, `core`, `shopping` und `shopping-ai`).
7. Ein Test, der jedes Feld über `/v1/sync` anlegt und zurückliest (Vorlage `ShoppingListItemTypeTests.Sync_ItemWithEveryField_RoundTripsEveryFieldExceptCreator`). Bei einem Datentyp, den nur der Server schreibt (`WrittenOnlyByServer()`, [Datentypen](#datentypen)), stattdessen ein Test, der ihn über den Server schreibt und über `/v1/sync` zurückliest, und ein Fall, in dem Kommandos eines Geräts auf ihn `rejected` mit `invalid` sind (Vorlage `AccountProfileTypeTests` und `account/profile/`).
8. Die Seite der App nach [Datentyp in der App anbinden](#datentyp-in-der-app-anbinden).

Kern und Endpunkt ändern sich dafür nicht.

## Vertrag

### Kennungen

| Kennung | Vergibt | Regel |
| --- | --- | --- |
| Konto | Server, aus der Anmeldung | steht nie im Body einer Anfrage und in keiner Antwort |
| Gerät (`Murmli-Device-Id`) | App, je Installation und Anmeldung | endet mit der Abmeldung; dient der Grenze je Gerät, der Telemetrie, als Absender in den Meldungen an die betroffenen Konten ([Betroffene Konten](#betroffene-konten)) und dem Live-Kanal ([Live-Kanal](#live-kanal)), später Push |
| Bereich (`scopeId`) | App für Bereiche, die auf dem Gerät entstehen; Server für den persönlichen Bereich und Bereiche, die er selbst anlegt | bei einem geteilten Bereich zugleich die ID seines Wurzel-Datensatzes, bei Listen also die ID der Liste |
| Datensatz (`recordId`, in Antworten `id`) | wer ihn anlegt, meist die App | gibt es je Datentyp nur einmal, über alle Bereiche hinweg; bei einem Einzel-Datentyp ([Datentypen](#datentypen)) die Bereichs-ID |
| Kommando (`id`, in Ergebnissen `commandId`) | App | gilt je Konto, ein fremdes Konto kann eine ID nicht vorab belegen; der Server führt jede ID höchstens einmal aus |
| Mitglied (`memberId`, Verweise wie `changedBy`) | Server | Kennung einer Person innerhalb eines Bereichs anstelle der Konto-ID |
| Datentyp, Kommandoart | fest im Code | Namen in camelCase, etwa `shoppingListItem`; Kommandoarten `create`, `setFields`, `delete` |

Version und Token vergibt der Server ([Token](#token)).

Alle IDs, die ein Gerät vergibt, sind zufällige UUIDs der Version 4 aus einer kryptografisch sicheren Quelle. Zeitlich sortierte Varianten sind ausgeschlossen: Mitglieder eines Bereichs sehen die IDs der anderen und könnten deren nächste IDs sonst vorhersagen und belegen. Eine UUID anderer Version macht ein Kommando `invalid`, als Geräte-ID die ganze Anfrage zur 400.

### Bereiche und Mitglieder

Jedes Konto hat genau einen persönlichen Bereich (`kind: "personal"`) für private Daten, etwa die Reihenfolge der Kategorien der Einkaufsliste ([Einkaufsliste](#einkaufsliste)), die Einstellungen des Kontos ([Einstellungen des Kontos](#einstellungen-des-kontos)) und den Anzeigenamen ([Anzeigename des Kontos](#anzeigename-des-kontos)). Der Server legt ihn beim ersten Abgleich des Kontos an, mit ihm die erste Einkaufsliste ([Einkaufsliste](#einkaufsliste)) und das Profil des Kontos; setzt oder bestätigt der Nutzer seinen Anzeigenamen vorher, legt `PUT /v1/users/me/display-name` ihn samt beidem an ([Anzeigename des Kontos](#anzeigename-des-kontos)), ebenso `POST /v1/invitations/join`, wenn er vorher einem Bereich beitritt ([Beitritt](#beitritt)). Geräte erfahren alles nur über den Abgleich; bis zum ersten abgeschlossenen Abgleich nach der Anmeldung nimmt die App keine Kommandos an ([Schreiben](#schreiben)).

Ein geteilter Bereich, bei Einkaufslisten `kind: "shoppingList"`, entsteht nur mit dem `create` seines Wurzel-Datensatzes, bei Listen der Liste selbst. Seine ID ist die des Wurzel-Datensatzes, der Absender wird sein Besitzer, bis ein Mitglied den Besitz übernimmt ([Besitzwechsel](#besitzwechsel)). Jedes andere Kommando in einen Bereich, den es nicht gibt, ist `noAccess` und legt nichts an. Den Wurzel-Datensatz löscht nur der Besitzer, danach ist der Bereich mit allen Datensätzen und Mitgliedseinträgen für alle weg. Mitgliedschaft ändert kein Kommando, sie ändert sich nur online über die Endpunkte des Teilens ([Mitgliedschaft](#mitgliedschaft)).

Sichtbar sind einem Konto sein persönlicher Bereich und jeder geteilte Bereich, in dem es einen aktiven Mitgliedseintrag hat und dessen Wurzel-Datentyp in `dataTypes` steht. Geteilte Bereiche, deren Wurzel-Datentyp nicht in `dataTypes` steht, schickt der Server nicht, nimmt sie nicht ins Token auf und meldet sie nicht als entfernt: Eine alte App sieht nie einen Bereich, den sie nicht darstellen kann, eine aktualisierte verwirft ihr Token und bekommt ihn mit dem vollständigen Stand.

Der Block eines geteilten Bereichs nennt in `members` immer alle Mitgliedseinträge, der persönliche Bereich hat keine. Ein Eintrag ist `{ memberId, name, role, state, isOwn, ownershipOffered }`, `isOwn` kennzeichnet den eigenen, `ownershipOffered` den, dem der Besitzer den Besitz des Bereichs angeboten hat ([Besitzwechsel](#besitzwechsel)). `ownershipOffered` steht an jedem Eintrag, `true` ist es nur in Antworten an Geräte des Besitzers und des Empfängers; alle übrigen Mitglieder sehen an jedem Eintrag `false`. Datensätze nennen Personen nur über die Mitglieds-ID, etwa in `changedBy`; Konto-IDs stehen in keiner Antwort. `name` ist der Anzeigename des Kontos ([authentication.md](authentication.md#datenmodell)): Den Eintrag des Besitzers schreibt das Anlegen des Bereichs mit dem Namen, den es nach der Sperre des persönlichen Bereichs liest, den eines Mitglieds ebenso der Beitritt ([Mitgliedschaft](#mitgliedschaft)). Bekommt ein Konto ohne Namen einen (`EnsureDisplayNameAsync`) oder setzt oder bestätigt der Nutzer seinen Namen (`ChangeDisplayNameAsync`), übernimmt der Kern ihn danach in jeden aktiven Eintrag des Kontos mit abweichendem Namen, je Bereich in einer eigenen Transaktion unter der Sperre erst des persönlichen Bereichs, dann des Bereichs, und erhöht dessen Version; so bekommen auch die leeren Einträge aus der Zeit vor dem Anzeigenamen den Namen. Ehemalige Einträge (`state: "former"`) behalten ihren Namen. Scheitert die Übernahme in einen Bereich an einer Störung, bleibt der Name gesetzt; ein erneutes Setzen oder Bestätigen ([api.md](api.md#anzeigename)) oder spätestens der nächste Aufräum-Lauf ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)) holt sie nach. Zwei schnelle Änderungen des Namens oder ein Beitritt während einer Änderung enden mit dem neuesten Namen: Jeder Schreiber liest den festgeschriebenen Namen unter der Sperre des persönlichen Bereichs. Der Besitzer hat den Eintrag mit `role: "owner"`, wer über eine Einladung beitritt, einen mit `role: "member"`, beide mit `state: "active"`; nimmt ein Mitglied den angebotenen Besitz an, tauschen sein Eintrag und der des bisherigen Besitzers die Rollen ([Besitzwechsel](#besitzwechsel)). Wer einen Bereich verlässt, daraus entfernt wird, dessen Besitzer das Teilen beendet oder wer sein Konto löscht, hat danach einen ehemaligen Eintrag (`state: "former"`) mit seinem letzten Namen, solange ein Datensatz des Bereichs auf ihn verweist, sonst keinen mehr ([Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)).

### Anfrage

`POST /v1/sync`, nur mit Anmeldung. Das OpenAPI-Dokument beschreibt den Endpunkt, Kommandos und `fields` aber nur als freie Objekte; die Felder je Datentyp stehen in diesem Dokument ([Einkaufsliste](#einkaufsliste)).

| Header | Regel |
| --- | --- |
| `Authorization: Bearer <JWT>` | wie bei jedem Endpunkt |
| `Murmli-Device-Id` | Pflicht, UUID der Version 4 in der Form mit Bindestrichen (`6b0f3c2e-7a43-4c4f-9d0b-2f1c9d6a8e11`) |
| `Content-Type: application/json` | Pflicht, sonst 415 |
| `Accept-Encoding: gzip` | optional, erlaubt gzip für vollständige Stände ([Kompression](#kompression)); dart:io sendet ihn immer |

Einen Header für die App-Version gibt es nicht ([Reserviert](#reserviert)).

Body:

| Feld | Typ | Pflicht | Bedeutung |
| --- | --- | --- | --- |
| `token` | String oder `null` | nein | Token der letzten Antwort; fehlt beim ersten Abgleich und für eine Reparatur |
| `dataTypes` | Array von Strings | ja | Datentypen, die diese Version der App versteht |
| `commands` | Array | ja, darf leer sein | wartende Kommandos in der Reihenfolge ihrer Entstehung (die App lässt gehaltene Kommandos aus und hält die Reihenfolge dabei je Datensatz, [Halten und Zurücknehmen](#halten-und-zurücknehmen)), höchstens `settings.maxCommandsPerRequest`, der ganze UTF-8-Body höchstens `settings.maxRequestBytes` Byte ([Vorgaben](#vorgaben)) |
| `pendingCommandCount` | ganze Zahl | nein | Länge der Warteschlange beim Senden, samt den Kommandos dieser Anfrage (Telemetrie) |
| `oldestPendingCommandAgeSeconds` | ganze Zahl | nein | Alter des ältesten wartenden Kommandos in Sekunden nach der korrigierten Uhr des Geräts (Telemetrie) |

Unbekannte Felder im Rahmen der Anfrage ignoriert der Server.

`pendingCommandCount` und `oldestPendingCommandAgeSeconds` nutzt der Server nur für die Telemetrie ([telemetry.md](telemetry.md#abgleich)), negative Werte lässt er weg.

Kommando:

| Feld | Typ | Regel |
| --- | --- | --- |
| `id` | UUID v4 | Kommando-ID, eindeutig je Konto |
| `kind` | String | `create`, `setFields` oder `delete` |
| `scopeId` | UUID v4 | Bereich des Ziels |
| `dataType` | String | Datentyp, den der Server kennt und der in `dataTypes` steht |
| `recordId` | UUID v4 | beim Wurzel-Datentyp eines geteilten Bereichs und bei einem Einzel-Datentyp gleich `scopeId`, bei jedem anderen Datentyp verschieden |
| `time` | ganze Zahl | Zeitpunkt der Aktion in Unix-Millisekunden nach der korrigierten Uhr des Geräts ([Zeit](#zeit)), von `-62135596800000` bis `253402300799999`; ein Wert in Mikrosekunden liegt darüber und ist `invalid` |
| `fields` | Objekt | nur bei `create` und `setFields`, bei `setFields` nicht leer; bei `delete` fehlt es oder ist `null` |

Ein Kommando mit einem unbekannten Feld, einem doppelten Feldnamen (auch in `fields`) oder einem fehlerhaften Wert lehnt der Server als `invalid` ab; die anderen Kommandos der Anfrage berührt das nicht.

Regeln für `fields`:

- Ein Datentyp verbindet Felder zu Gruppen, die nur gemeinsam gewinnen oder verlieren, etwa Menge und Einheit; ein einzelnes Feld ist seine eigene Gruppe. Nennt ein Kommando ein Feld einer Gruppe, nennt es alle.
- `setFields` trägt nur die Gruppen, die sich geändert haben. Eine ältere App kann so ein Feld, das sie nicht kennt, nie überschreiben.
- Felder, die nur beim Anlegen gelten, nimmt der Server nur mit `create` an.
- Felder des Servers (etwa `createdAt`, `changedAt`, `changedBy`) setzt nur der Server. Nennt ein Kommando eines, ist es `invalid`; der Server übernimmt so nie einen gesendeten Verweis auf eine Person.
- Fehlt ein Feld bei `create`, gilt sein Standard: `null`, wo erlaubt, ein leerer Text bei Mindestlänge 0, bei Wahrheitswerten deren Standard. Pflichtfelder müssen dabei sein.

| Wertart | JSON | Prüfung |
| --- | --- | --- |
| Text | String | Länge in UTF-16-Einheiten (wie `String.length` in Dart), kein U+0000, keine einzelnen Surrogates, je Feld eventuell ein Muster; der Server speichert den Text genau so |
| Zahl | Zahl | Wertebereich und höchstens erlaubte Nachkommastellen |
| Wahrheitswert | `true` oder `false` | – |
| Wahrheitswert oder null | `true`, `false` oder `null` | – |
| Schlüssel | String | aus einer festen Menge, etwa dem Katalog der [Einkaufsliste](#einkaufsliste) |
| Liste von Schlüsseln | Array von Strings | jeder Eintrag aus einer festen Menge, keiner doppelt, kein `null`; leer erlaubt, der Server speichert die Reihenfolge genau so |
| Zeitpunkt | ganze Zahl | Unix-Millisekunden im Wertebereich von `time` |

`null` nur, wo der Datentyp es erlaubt. Jeder Verstoß, ein unbekannter oder doppelter Feldname, eine unvollständige Gruppe, ein leeres `setFields`, `fields` bei `delete` oder ein fehlendes Pflichtfeld bei `create` macht nur dieses Kommando `invalid`.

```http
POST /v1/sync HTTP/1.1
Authorization: Bearer eyJhbGciOi...
Murmli-Device-Id: 6b0f3c2e-7a43-4c4f-9d0b-2f1c9d6a8e11
Content-Type: application/json
Accept-Encoding: gzip

{
  "token": "AY7M2xR...Ug",
  "dataTypes": ["shoppingList", "shoppingListItem"],
  "pendingCommandCount": 3,
  "oldestPendingCommandAgeSeconds": 42,
  "commands": [
    {
      "id": "5b2b1a0e-6a4f-4c43-9a4b-2a3f0c7e9d11",
      "kind": "create",
      "scopeId": "0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90",
      "dataType": "shoppingListItem",
      "recordId": "c1e2d3f4-0a1b-4c2d-8e3f-405162738495",
      "time": 1795400000123,
      "fields": { "name": "Hafermilch", "quantity": 1, "unit": "liter", "category": "dairy", "checked": false, "language": "de" }
    },
    {
      "id": "8d7c6b5a-4f3e-4d2c-9b1a-0f1e2d3c4b5a",
      "kind": "setFields",
      "scopeId": "0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90",
      "dataType": "shoppingListItem",
      "recordId": "c1e2d3f4-0a1b-4c2d-8e3f-405162738495",
      "time": 1795400000456,
      "fields": { "checked": true }
    },
    {
      "id": "1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
      "kind": "delete",
      "scopeId": "0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90",
      "dataType": "shoppingListItem",
      "recordId": "aa11bb22-cc33-4d44-8e55-ff6677889900",
      "time": 1795400000789
    }
  ]
}
```

### Antwort

Status 200 mit `Content-Type: application/json; charset=utf-8`, auch wenn einzelne Kommandos scheitern.

| Feld | Inhalt |
| --- | --- |
| `results` | ein Ergebnis je verarbeitetem Kommando, nach Position: `results[i]` gehört zu `commands[i]`. Immer ein Anfang von `commands`; endet früher nach `failed` oder wenn die Zeit für Kommandos einer Anfrage aufgebraucht ist (20 s, das erste Kommando läuft immer) |
| `scopes` | ein Block je Bereich mit Neuigkeiten: `scopeId`, `kind`, `fullState`, `records`, `deletedRecords`, `members` |
| `removedScopes` | Bereiche, die das Gerät entfernen muss: `{ scopeId, removedByOwnAccount }` ([Entfernte Bereiche](#entfernte-bereiche)) |
| `coversAllScopes` | `true` genau dann, wenn die Anfrage kein lesbares Token hatte oder eines mit fremder Kennung der Datenbank |
| `token` | neues Token |
| `hasMore` | derzeit immer `false` ([Reserviert](#reserviert)) |
| `serverTime` | Uhrzeit des Servers in Unix-Millisekunden, gelesen, wenn die Antwort fertig ist ([Zeit](#zeit)) |
| `settings` | Vorgaben an das Gerät ([Vorgaben](#vorgaben)) |

- Jedes Feld des Rahmens steht immer in der Antwort, auch leer oder `false`. Eine Antwort ist ein einziges JSON-Dokument, ein abgeschnittener Body lässt sich so nie lesen.
- Ein Ergebnis ist `{ commandId, status }`, dazu `reason` nur bei `rejected`, `cause` nur bei `ignored` und `original` (`{ status, reason?, cause? }`) nur bei `alreadyProcessed`. `commandId` ist `null`, wenn das Kommando keine gültige ID hatte.
- Ein Datensatz ist `{ dataType, id, fields }`, ein eigenes Objekt, damit das Gerät einen einzelnen unlesbaren überspringen kann. `fields` trägt den vollständigen aktuellen Stand: alle Felder, die Geräte sehen, samt der Felder des Servers wie `createdAt` und `changedAt`, nie Versionen, Zeitpunkte je Gruppe oder Felder, die der Server nicht an Geräte gibt.
- Ein Eintrag in `deletedRecords` ist `{ dataType, id }` und gilt nur für den Datensatz mit dieser ID in diesem Bereich.
- Innerhalb eines Blocks steht jeder Datensatz höchstens einmal, nie zugleich als Datensatz und als Löschung.
- Reihenfolge: erst der persönliche Bereich, dann aufsteigend nach Bereichs-ID; Datensätze nach Datentyp in einer festen Reihenfolge des Servers, dann nach ID.

Das Gerät prüft zuerst den Rahmen: Ergebnisse, Token, Kennzeichen und Aufbau. Passt er nicht, ist die Antwort unlesbar und das Gerät wendet nichts an; einen einzelnen Datensatz, den es nicht lesen kann, überspringt es und meldet ihn. Dann arbeitet es die Antwort in einer einzigen lokalen Transaktion ein ([Abgleichsrunde der App](#abgleichsrunde-der-app)):

1. Prüfen, dass Token und Stand-Zähler (`localStateGeneration`, steigt mit jedem Löschen der lokalen Daten und jedem Verwerfen des Tokens) noch die der Anfrage sind, sonst die Antwort verwerfen.
2. Bei `coversAllScopes: true` jeden lokalen Bereich entfernen, den die Antwort nicht enthält.
3. Die Bereiche aus `removedScopes` mit ihren Datensätzen, Mitgliedern und wartenden Kommandos löschen.
4. Bei `fullState: true` den lokalen Stand des Bereichs durch `records` ersetzen, sonst `records` übernehmen und `deletedRecords` entfernen; `members` ersetzt die Mitgliedseinträge des Bereichs.
5. Kommandos mit Ergebnis aus der Warteschlange entfernen, außer bei `failed` und `accepted`; Kommandos ohne Ergebnis bleiben.
6. Alle noch wartenden Kommandos in ihrer Reihenfolge erneut auf die lokalen Daten anwenden, auch solche, die während der Runde entstanden sind. So überschreibt der Stand des Servers nie eine eigene Änderung, die er noch nicht kennt.
7. Token (nach einem Aussortieren in dieser Runde keins), Abweichung der Uhr und Vorgaben speichern, Hinweise älter als 30 Tage entfernen.

Meldet die Antwort `hasMore` oder hat die Runde mindestens ein Kommando entfernt, während noch welche warten, folgt die nächste Runde sofort.

```json
{
  "results": [
    { "commandId": "5b2b1a0e-6a4f-4c43-9a4b-2a3f0c7e9d11", "status": "alreadyProcessed", "original": { "status": "applied" } },
    { "commandId": "8d7c6b5a-4f3e-4d2c-9b1a-0f1e2d3c4b5a", "status": "ignored", "cause": "lostToNewer" },
    { "commandId": "1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d", "status": "ignored", "cause": "targetDeleted" }
  ],
  "scopes": [
    {
      "scopeId": "0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90",
      "kind": "shoppingList",
      "fullState": false,
      "records": [
        {
          "dataType": "shoppingListItem",
          "id": "c1e2d3f4-0a1b-4c2d-8e3f-405162738495",
          "fields": { "name": "Hafermilch", "quantity": 1, "unit": "liter", "category": "dairy", "checked": false, "language": "de", "createdAt": 1795400000123, "changedAt": 1795400000600, "changedBy": "6e1c0b8a-3f2d-4a5e-9b7c-8d9e0f1a2b3c" }
        }
      ],
      "deletedRecords": [ { "dataType": "shoppingListItem", "id": "aa11bb22-cc33-4d44-8e55-ff6677889900" } ],
      "members": [
        { "memberId": "6e1c0b8a-3f2d-4a5e-9b7c-8d9e0f1a2b3c", "name": "Murmli 4821", "role": "owner", "state": "active", "isOwn": true, "ownershipOffered": false },
        { "memberId": "2d4f6a8c-0e1b-4c3d-9e5f-7a9b1c3d5e7f", "name": "Anna", "role": "member", "state": "active", "isOwn": false, "ownershipOffered": true }
      ]
    }
  ],
  "removedScopes": [ { "scopeId": "77aa66bb-55cc-4d44-9e33-ff2211009988", "removedByOwnAccount": true } ],
  "coversAllScopes": false,
  "token": "AY7M2xR...Gw",
  "hasMore": false,
  "serverTime": 1795400043000,
  "settings": { "pollIntervalSeconds": 60, "maxCommandsPerRequest": 500, "maxRequestBytes": 1000000, "liveHeartbeatSeconds": 25, "liveReconnectWindowSeconds": 5 }
}
```

Der häufigste Fall, ein Abruf ohne Änderungen, wiederholt das Token der Anfrage, hier das der Antwort oben:

```json
{ "results": [], "scopes": [], "removedScopes": [], "coversAllScopes": false, "token": "AY7M2xR...Gw", "hasMore": false, "serverTime": 1795400103000, "settings": { "pollIntervalSeconds": 60, "maxCommandsPerRequest": 500, "maxRequestBytes": 1000000, "liveHeartbeatSeconds": 25, "liveReconnectWindowSeconds": 5 } }
```

### Ergebnisse

| `status` | Bedeutung | Gerät |
| --- | --- | --- |
| `applied` | Der Datensatz wurde angelegt oder gelöscht, oder mindestens eine Gruppe wurde übernommen. | Kommando aus der Warteschlange entfernen |
| `ignored` mit `cause` | Das Kommando hat gegen einen neueren Stand verloren (`lostToNewer`), oder sein Ziel ist gelöscht oder fehlt (`targetDeleted`). | entfernen, ohne Hinweis |
| `rejected` mit `reason` | Das Kommando war nicht erlaubt oder ungültig. | entfernen und einen Hinweis mit Ziel, Art und Grund ablegen |
| `alreadyProcessed` mit `original` | Die Kommando-ID kennt der Server schon. `original` trägt das ursprüngliche Ergebnis (nie `failed` oder `alreadyProcessed`), damit ein Hinweis nicht verloren geht, wenn die erste Antwort nie ankam. | wie beim ursprünglichen Ergebnis |
| `failed` | Ein Fehler, der an genau diesem Kommando liegt. Der Server speichert nichts dazu und verarbeitet die folgenden Kommandos dieser Anfrage nicht mehr. | behalten und später erneut senden; scheitert dasselbe Kommando wiederholt, sortiert das Gerät es aus ([Aussortieren](#aussortieren)) |

`accepted` ist reserviert ([Reserviert](#reserviert)). Störungen der Datenbank oder des Dienstes sind nie `failed`, sondern ein [Fehler der ganzen Anfrage](#fehler-der-ganzen-anfrage) mit Wartezeit; sonst sortierten Geräte bei einer längeren Störung gültige Kommandos aus.

| `reason` | Bedeutung |
| --- | --- |
| `noAccess` | kein Zugriff: kein Mitglied, Rolle reicht nicht, Bereich gibt es nicht, oder die ID liegt in einem anderen Bereich (dieselbe Antwort wie ohne Recht, nichts vom fremden Datensatz) |
| `limitExceeded` | Grenze überschritten: Datensätze je Bereich oder eigene Bereiche je Konto ([Grenzen](#grenzen)) |
| `invalid` | ungültig: unbekannte Art, fehlende, unbekannte oder unzulässige Werte, Datentyp nicht in `dataTypes` oder nicht passend zur Art des Bereichs |
| `clockAhead` | Uhr geht vor: Zeitpunkt mehr als 5 Minuten nach der Uhr des Servers |
| `tooOld` | zu alt: Zeitpunkt mehr als 45 Tage vor der Uhr des Servers |
| `accountMayNotWrite` | reserviert: Konto darf nicht schreiben ([#133](https://github.com/Murmli/MurmliV2/issues/133)) |

Ein Gerät behandelt einen unbekannten Grund wie `invalid` und eine unbekannte Ursache wie `lostToNewer`. Regeln eines Datentyps, die ein Kommando ignorieren, nutzen `lostToNewer` (still zusammenführen), Regeln, die ablehnen, einen vorhandenen Grund. Treffen bei der Prüfung vor der Verarbeitung mehrere Gründe zu, gewinnt `invalid` vor `tooOld` vor `clockAhead`.

- Der Server verarbeitet jedes Kommando für sich, in der Reihenfolge der Anfrage. Die Anfrage als Ganzes ist nicht atomar: Verarbeitete Kommandos bleiben verarbeitet, auch wenn die Anfrage danach scheitert, und kommen beim erneuten Senden als `alreadyProcessed` zurück.
- `alreadyProcessed` trägt immer das gespeicherte Ergebnis, auch wenn der Server eine Verarbeitung nach einem unklaren Commit wiederholt oder dieselbe Anfrage zweimal gleichzeitig ankommt. Ein spät erneut gesendetes Kommando, das schon verarbeitet ist, wird so nie `tooOld`, solange der Server seine Kommando-ID kennt; ist sie aufgeräumt, ist ein übernommenes Kommando ohnehin älter als die Aufbewahrung und wird `tooOld`, ein abgelehntes oder ignoriertes prüft der Server neu ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)).
- Fehlt eines der Felder `id`, `kind`, `scopeId`, `dataType`, `recordId` und `time`, lässt es sich nicht lesen (IDs keine UUID v4, `time` keine ganze Zahl im erlaubten Wertebereich) oder kennt der Server Art oder Datentyp nicht, speichert er das Kommando nicht; es bekommt bei jeder Wiederholung wieder `rejected` mit `invalid`.
- Nach `failed` verarbeitet der Server ein erneut gesendetes Kommando neu.
- Zwei Konten können dieselbe Kommando-ID nutzen, ohne sich zu stören.

Hinweise, entschieden am 2026-11-22 wie in [#148](https://github.com/Murmli/MurmliV2/issues/148) vorgeschlagen (offene Punkte 125a und 125b aus [#122](https://github.com/Murmli/MurmliV2/issues/122)): Zu `rejected` und zu aussortierten Kommandos (`parkedCommand`) zeigt die App eine allgemeine Snackbar für alle zusammen und nennt als einzigen Grund eigens „Uhr geht vor“ (`clockAhead`, mit der Aktion „Mehr“), später auch „Konto darf nicht schreiben ([#133](https://github.com/Murmli/MurmliV2/issues/133))“. Zu `ignored` gibt es keinen Hinweis, auch nicht, wenn das Ziel gelöscht wurde (`targetDeleted`). Der Vertrag liefert in jedem Fall Grund oder Ursache und das Ziel. Eine Liste, die von außen verschwindet (`removedScope`), nennt die App mit Namen: die geöffnete in der Listenauswahl, jede andere in einer Snackbar. Gezeigte Hinweise löscht sie aus `sync_notices` ([app.md](app.md#einkaufsliste)).

### Zeit

- Alle Zeitpunkte im Vertrag sind ganze Unix-Millisekunden in UTC (`time`, `serverTime`, Felder wie `createdAt`), Dauern ganze Sekunden (`oldestPendingCommandAgeSeconds`, `pollIntervalSeconds`).
- Der Zeitpunkt eines Kommandos ist der Moment der Aktion nach der Uhr des Geräts, korrigiert um die zuletzt bekannte Abweichung zur Uhr des Servers. Korrigiert wird beim Entstehen des Kommandos, nicht beim Senden oder am Server: Die Laufzeit einzelner Anfragen schwankt, eine Korrektur je Anfrage könnte die Reihenfolge zweier schneller Aktionen desselben Geräts vertauschen.
- Abweichung: `serverTime` minus die Uhr des Geräts in dem Moment, in dem die Antwort ankommt. Der Server liest `serverTime`, wenn die Antwort fertig ist (nach der letzten Abfrage), nie zu Beginn der Anfrage und nie aus der Verarbeitung eines Kommandos.
- Kleine Sprünge der Uhr nach hinten gleicht das Gerät aus: Liegt die Uhr bis zu 5 Minuten hinter dem Zeitpunkt seines letzten Kommandos, etwa nach einer automatischen Korrektur, nimmt es dessen Zeitpunkt, damit eine Aktion nicht gegen die eigene vorige verliert. Bei einem größeren Sprung gilt die Uhr, wie sie ist; sonst zöge eine einmal weit vorgestellte Uhr alle späteren Kommandos mit in die Zukunft.
- Der Server kürzt seine Uhr auf ganze Millisekunden und lehnt Zeitpunkte mehr als 5 Minuten in der Zukunft (`clockAhead`) und mehr als 45 Tage in der Vergangenheit (`tooOld`) ab ([Konfliktregeln](#konfliktregeln)).

### Token

- Das Gerät behandelt das Token als undurchsichtig: Es speichert es, schickt es unverändert zurück und liest nie etwas daraus.
- Ein unlesbares Token ist nie ein Fehler, der Server antwortet dann mit dem vollständigen Stand.
- Ist der Stand unverändert, kommt dasselbe Token zurück. Darauf bauen die Prüfung der App auf veraltete Antworten und die Simulation ([#136](https://github.com/Murmli/MurmliV2/issues/136)).
- Das neue Token nennt jeden sichtbaren Bereich mit der Version, bis zu der das Gerät nach dieser Antwort alle Änderungen kennt; ein Abruf verpasst so keine Änderung.
- Das Gerät darf jederzeit ohne Token anfragen, um sich zu reparieren, seine Warteschlange behält es dabei. Es verwirft sein Token etwa nach einem Update, das neue Datentypen oder Felder kennt, und wenn es ein Kommando aussortiert ([Aussortieren](#aussortieren)).
- Das Token ist weder geheim noch signiert: Ein gefälschtes schadet nur dem eigenen Gerät, weil der Server Sichtbarkeit und Mitgliedschaft bei jeder Anfrage selbst prüft; es kann den Server aber bis zu 100 Logs `SyncScopeRemoved` je Antwort schreiben lassen ([telemetry.md](telemetry.md#entscheidungen)).

Aufbau, nur für das Backend: base64url ohne Padding über diese Bytes.

| Bytes | Inhalt |
| --- | --- |
| 1 | Format, `0x01` |
| 16 | Kennung der Datenbank (GUID-Bytes, big-endian) |
| 28 je Bereich, streng aufsteigend nach den Bytes der Bereichs-ID | Bereichs-ID (16, big-endian), Epoche (4, int32 big-endian), Version (8, int64 big-endian) |

Kennung der Datenbank und Epoche zeigen, dass ein Token zu einem anderen Verlauf gehört; der Vergleich der Versionen allein genügt dafür nicht. Die Epoche ist zufällig und entsteht mit dem Bereich. Die Kennung der Datenbank erneuert ein Mensch nach dem Einspielen einer Sicherung, denn danach zählt der Server von einem älteren Stand weiter und überholt die Version im Token irgendwann. Unlesbar ist ein Token mit fehlerhaftem base64url, unbekanntem Format, einer Länge ungleich 17 + 28 × n oder nicht streng aufsteigenden Bereichs-IDs. Größe: 17 + 28 × n Byte, bei den höchstens 85 Bereichen, die das Teilen erlaubt (42 eigene, 42 fremde, der persönliche), 2.397 Byte oder rund 3,2 KB Text je Anfrage und Antwort.

### Vollständiger Stand und Änderungen

Hat die Anfrage keine Kommandos und nennt ihr lesbares Token mit der aktuellen Kennung der Datenbank genau die sichtbaren Bereiche mit unveränderten Epochen und Versionen, enthält die Antwort keine Blöcke und wiederholt das Token. Sonst bekommt ein sichtbarer Bereich den vollständigen Stand, wenn:

| Bedingung | `coversAllScopes` |
| --- | --- |
| kein Token oder ein unlesbares | `true` |
| Kennung der Datenbank im Token weicht ab | `true` |
| das Token nennt den Bereich nicht | `false` |
| die Epoche weicht ab | `false` |
| die Version im Token liegt unter der Untergrenze des Bereichs | `false` |
| die Version im Token liegt über der des Servers | `false` |
| über der Version im Token liegen mehr Löschmarkierungen der Datentypen aus `dataTypes` als die Schwelle: die Summe der Höchstzahlen an Datensätzen je Bereich über die Datentypen der Art ohne Einzel-Datentypen | `false` |
| ein `delete` des Wurzel-Datensatzes dieses Bereichs in dieser Anfrage wurde nicht angewendet | `false` |

Sonst gibt eine Version im Token unter der des Servers einen Block mit allem darüber: geänderte Datensätze, Löschungen und bei geteilten Bereichen `members`. Bei gleicher Version gibt es keinen Block, außer der mitgelieferte Stand verlangt einen. Der Server schickt nur Datensätze und Löschungen der Datentypen aus `dataTypes`.

- Mit `coversAllScopes: true` trägt die Antwort jeden sichtbaren Bereich mit vollständigem Stand, auch den leeren persönlichen, und das Gerät entfernt jeden lokalen Bereich, den sie nicht enthält. Ohne diese Regel bliebe ein Bereich für immer auf dem Gerät, den das Konto verloren hat, während das Gerät gerade kein Token schickte.
- Der Server darf für einen Bereich jederzeit den vollständigen Stand schicken. Das Gerät ersetzt dann den lokalen Stand des Bereichs und wendet seine wartenden Kommandos erneut an.
- Untergrenze: Das Aufräumen entfernt Löschmarkierungen, die älter als 45 Tage sind, und hebt dabei die Untergrenze ihres Bereichs an ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)). Ein Token darunter könnte entfernte Löschungen verpasst haben und bekommt den vollständigen Stand. Jede Revision, die `/v1/sync` bedient, beachtet die Untergrenze, so trifft ein Zurücknehmen des Aufräumens oder ein Rollback auf eine ältere Revision nie auf einen Leser ohne sie.

#### Mitgelieferter Stand

Zu jedem Kommando, dessen Ergebnis weder `applied` noch das reservierte `accepted` ist, liefert der Server den aktuellen Stand seines Ziels mit, unabhängig vom Token. Das gilt auch für jedes `alreadyProcessed`, gleich mit welchem Original, und für `failed`. Ziel ist bei `alreadyProcessed` das gespeicherte des ersten Kommandos mit dieser ID, sonst das des Kommandos:

1. Sieht das Konto den Bereich nach der Verarbeitung nicht: nie ein Datensatz; der Bereich steht in `removedScopes`, außer er ist nur deshalb nicht sichtbar, weil sein Wurzel-Datentyp nicht in `dataTypes` steht ([Bereiche und Mitglieder](#bereiche-und-mitglieder)), bei `failed` nur, wenn das Token ihn nennt ([Entfernte Bereiche](#entfernte-bereiche)).
2. War das Kommando das `delete` eines Wurzel-Datensatzes: der vollständige Stand des Bereichs. Das Gerät hat den Bereich schon lokal entfernt, der Wurzel-Datensatz allein brächte die übrigen Datensätze nicht zurück.
3. Hat der Bereich in dieser Antwort schon den vollständigen Stand: nichts weiter.
4. Steht der Datentyp nicht in `dataTypes`: nichts.
5. Gibt es den Datensatz in diesem Bereich: der Datensatz im Block des Bereichs.
6. Sonst: `{ dataType, id }` in `deletedRecords` des Blocks, auch wenn die ID in einem fremden Bereich liegt, der nie genannt wird.

Der Server sucht nur im genannten Bereich, eine fremde Bereichs-ID gelangt so nie an das Gerät. Ein Kommando, das der Server nicht speichert, liefert sein Ziel mit, wenn sich `scopeId` und `recordId` als UUID lesen lassen (gleich welcher Version) und der Server den Datentyp kennt. Ohne diese Regel bliebe ein vorläufiger Wert dauerhaft auf dem Gerät stehen, wenn genau die Antwort mit der Ablehnung verloren geht.

#### Entfernte Bereiche

`removedScopes` nennt jeden Bereich, den das Token nennt oder auf den ein Kommando der Anfrage mit lesbarem Ziel und einem Ergebnis außer `failed` und dem reservierten `accepted` zielte (bei `alreadyProcessed` das gespeicherte), und den das Konto nach der Verarbeitung nicht sieht, außer er ist nur deshalb nicht sichtbar, weil sein Wurzel-Datentyp nicht in `dataTypes` steht. So verschwindet auch eine Liste, die ein anderes Gerät desselben Kontos gelöscht hat, bevor dieses Gerät sie je im Token hatte. Ein `failed` bringt dagegen nie einen Bereich in `removedScopes`, den nicht schon das Token hineinbringt: Das Gerät behält das Kommando und sendet es erneut; scheitert etwa das `create` einer neuen Liste, verlöre es sonst die Liste samt diesem Kommando. `removedByOwnAccount` ist `true`, wenn ein Gerät des Kontos oder der Server in dessen Namen ([Server als Schreiber](#server-als-schreiber)) den Wurzel-Datensatz des Bereichs gelöscht hat oder wenn das Konto den Bereich verlassen hat (seine Zeile in `sync.departures`, [Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)), auch wenn der Besitzer den Bereich danach löscht. Ein Beitritt löscht diese Zeile: Wer verlässt, wieder beitritt und dann entfernt wird, bekommt `false`, wer entfernt wird, wieder beitritt und dann verlässt, `true`. Das Gerät löscht den Bereich mit Datensätzen, Mitgliedern und wartenden Kommandos und legt einen Hinweis ab, außer bei `removedByOwnAccount: true`.

### Kompression

Der Server komprimiert eine Antwort genau dann mit gzip, wenn mindestens ein Block `fullState: true` hat und `Accept-Encoding` `gzip` mit einem q über 0 nennt. Dann trägt sie genau `Content-Encoding: gzip`, ein einziger Wert in Kleinbuchstaben, denn dart:io entpackt nur bei genau diesem Wert. Jede Antwort mit Status 200 trägt `Vary: Accept-Encoding`. Antworten ohne vollständigen Stand bleiben unkomprimiert ([Entscheidungen](#entscheidungen)), ebenso jede Antwort mit einem anderen Status als 200.

`Accept-Encoding` liest der Server nach RFC 9110 als Liste von Einträgen, getrennt durch Kommas:

- Groß- und Kleinschreibung zählen nicht, Leerzeichen um `;` sind erlaubt, ein Eintrag ohne `q` hat q = 1.
- Es zählt nur der erste Eintrag `gzip`, die Gewichte anderer Einträge, auch von `identity`, zählen nicht. `*`, `x-gzip` und `identity` nennen gzip nicht.
- Lässt sich der Header nicht vollständig lesen, etwa wegen eines q außerhalb von 0 bis 1 (`gzip;q=2`) oder eines anderen Parameters als `q` (`gzip;level=9`), oder enthält er keinen Eintrag, bleibt die Antwort unkomprimiert.
- Schließt der Header eine unkomprimierte Antwort aus (`identity;q=0`, `*;q=0`), ohne gzip zu erlauben, antwortet der Server trotzdem unkomprimiert, nie mit 406.

Wie stark der Server komprimiert, stellt `Sync:FullStateCompressionLevel` ein: `Optimal`, `Fastest` (Standard), `NoCompression` oder `SmallestSize`. Mit einem anderen Wert startet die API nicht.

### Fehler der ganzen Anfrage

Ein einzelnes Kommando lässt nie die ganze Anfrage scheitern. In den Fällen der Tabelle antwortet der Server mit Problem Details nach RFC 9457, auch ohne `Accept`-Header, und `type` ist eine Tag-URI `tag:murmli.de,2026:<code>`; ausgenommen sind die 415 aus dem Routing und die 401 aus der Anmeldung, beide ohne `type`. Die App macht jede zerstörende oder besondere Reaktion nur an `type` fest, nie am Statuscode allein, denn Zwischenstationen und das Framework liefern 401, 403, 404, 413, 415 und 503 auch selbst. Auf eine 401 erneuert sie wie bei jedem Endpunkt das Token der Anmeldung.

| Fall | Status | `<code>` | Header, Felder | Gerät |
| --- | --- | --- | --- | --- |
| Konto gibt es nicht (mehr), es wird gerade gelöscht oder wurde während der Anfrage gelöscht | 410 | `account-gone` | – | alle lokalen Daten samt Warteschlange, Token und Geräte-ID löschen, Anmeldung zeigen |
| App-Version wird nicht mehr unterstützt (reserviert, [#69](https://github.com/Murmli/MurmliV2/issues/69)) | 403 | `app-version-unsupported` | – | App bis zum Update sperren |
| Body über `maxRequestBytes` oder mehr als `maxCommandsPerRequest` Kommandos ([Vorgaben](#vorgaben)), nichts verarbeitet | 413 | `request-too-large` | Felder `maxRequestBytes` und `maxCommandsPerRequest`; eventuell `Connection: close` | mit halb so vielen Kommandos wiederholen; ist schon ein einzelnes Kommando zu groß, es aussortieren ([Aussortieren](#aussortieren)) |
| Rate-Limit: Anfragen je Gerät oder Konto, Kommandos je Konto | 429 | `rate-limited` | `Retry-After` in ganzen Sekunden, aufgerundet, mindestens 1 | genau so lange warten, dann wiederholen |
| Störung der Datenbank, Überlast, Frist der Anfrage (`Sync:RequestDeadline`, 45 s, höchstens 55 s und kürzer als die Zeitgrenze des Herunterfahrens der API, [azure.md](azure.md#herunterfahren)) überschritten | 503 | `service-unavailable` | `Retry-After`, eine zufällige ganze Zahl von Sekunden zwischen `Database:UnavailableRetryAfter` (10 s) und dem Doppelten | genau so lange warten, dann wiederholen |
| `Murmli-Device-Id` fehlt oder ist keine UUID v4, Body kein JSON, Rahmen mit falschen Typen oder ohne `dataTypes` bzw. `commands` | 400 | `invalid-request` | – | später wiederholen, mit wachsendem Abstand |
| `Content-Type` fehlt | 415 | `invalid-request` | – | später wiederholen, mit wachsendem Abstand |
| `Content-Type` ist kein JSON, weder `application/json` noch ein `+json`-Typ | 415 aus dem Routing, ohne Body | – | – | später wiederholen, mit wachsendem Abstand |
| Anmeldung abgelaufen oder ungültig | 401 aus der Anmeldung, ohne `type` | – | `WWW-Authenticate` | Token der Anmeldung erneuern und wiederholen; lehnt `auth` das ab, weil die Sitzung beendet ist, greift die Abmeldung ([#54](https://github.com/Murmli/MurmliV2/issues/54)); ist `auth` nicht erreichbar, wie die letzte Zeile |
| alles andere: sonstige Statuscodes, Zeitüberschreitung, kein Netz, unlesbare oder abgeschnittene Antwort | – | – | – | später wiederholen, mit wachsendem Abstand, nichts verwerfen |

Ist `token` oder ein Eintrag in `dataTypes` kein gültiger Unicode-Text (etwa ein einzelnes Surrogate als Escape `\ud800`) oder enthält der Name eines Felds im Rahmen ein einzelnes Surrogate als Escape, zählt das als Rahmen mit falschem Typ und ergibt 400 `invalid-request`; den Wert eines unbekannten Felds liest der Server nicht. Unlesbar im Sinn von [Token](#token) ist nur ein lesbarer String mit ungültigem Inhalt.

Nach Anmeldung und Abruf des Kontos prüft der Server in dieser Reihenfolge: Konto (410), fehlender `Content-Type` (415), Geräte-ID (400), Anfragen je Gerät und Konto (429), Größe des Bodys (413), JSON und Rahmen (400), Zahl der Kommandos (413), Kommandos je Konto (429). Die ersten vier Prüfungen laufen, bevor er den Body liest. Einen vorhandenen `Content-Type`, der kein JSON ist, beantwortet schon das Routing mit 415, vor allen diesen Prüfungen.

Ein Gerät entfernt ein Kommando nur wegen eines Ergebnisses in einer lesbaren Antwort oder weil es das Kommando nach den Regeln aus [Aussortieren](#aussortieren) aussortiert, nie wegen eines Statuscodes: Schon eine Zwischenstation, die mit 400 antwortet, kostete sonst Änderungen.

```json
{ "type": "tag:murmli.de,2026:service-unavailable", "title": "Service Unavailable", "status": 503, "traceId": "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01" }
```

Den Typ `service-unavailable` mit `Retry-After` liefert schon heute jeder Endpunkt, wenn der Abruf des Kontos zu Beginn jeder Anfrage oder das Schreiben des Tags der letzten Anfrage an einer Störung der Datenbank scheitert ([api.md](api.md#problem-typen)).

### Vorgaben

Jede Antwort trägt in `settings` Vorgaben des Servers, damit sie sich ohne neue App-Version ändern lassen, wenn die Zahl der Geräte wächst ([#140](https://github.com/Murmli/MurmliV2/issues/140)).

| Vorgabe | Standard | Bedeutung |
| --- | --- | --- |
| `pollIntervalSeconds` | 60 | Abstand des regelmäßigen Abrufs in Sekunden ([Steuerung der Runden](#steuerung-der-runden)) |
| `maxCommandsPerRequest` | 500 | Höchstzahl der Kommandos je Anfrage, das Gerät darf weniger senden |
| `maxRequestBytes` | 1000000 | Höchstgröße des UTF-8-Bodys einer Anfrage in Byte |
| `liveHeartbeatSeconds` | 25 | Abstand der Lebenszeichen auf dem [Live-Kanal](#live-kanal) in Sekunden |
| `liveReconnectWindowSeconds` | 5 | Zeitfenster in Sekunden, über das ein Gerät sein Wiederverbinden streut, wenn der Live-Kanal ohne Ankündigung endet; nach einer Ankündigung nennt der Server das Fenster in ihr ([Endpunkt und Ereignisse](#endpunkt-und-ereignisse)) |

- Jede Vorgabe ist für die App optional: Fehlt eine, behält das Gerät den zuletzt erhaltenen Wert, sonst nimmt es seinen eingebauten, für `maxRequestBytes` 1.000.000. Unplausible Werte ignoriert es ebenso ([Abgleichsrunde der App](#abgleichsrunde-der-app)). Innerhalb von `v1` können weitere dazukommen; die beiden zum Live-Kanal kamen so dazu.
- `maxRequestBytes` bindet das Gerät: Es serialisiert jede Anfrage und schickt weniger Kommandos, wenn der Body sonst größer wäre. Ein einzelnes Kommando, das allein die Grenze überschreitet, sortiert es aus wie nach „Anfrage zu groß“ ([Aussortieren](#aussortieren)). Die 413 des Servers ist nur ein Sicherheitsnetz.
- Am Server kommen die Werte aus `Sync:PollIntervalSeconds`, `Sync:MaxCommandsPerRequest`, `Sync:MaxRequestBytes`, `Sync:Live:HeartbeatSeconds` und `Sync:Live:UnannouncedReconnectWindowSeconds`.

### Verträglichkeit

- Bis zum ersten Live-Gang darf sich der Vertrag in `v1` auch inkompatibel ändern. Danach ändert er sich innerhalb einer Version nur rückwärtskompatibel: neue Felder, Datentypen, Arten von Bereichen, Kommandoarten, Gründe, Ursachen, Rollen und Vorgaben. Alles andere bekommt dann eine neue Version des Endpunkts ([api.md](api.md#versionierung)). Es laufen immer die aktuelle Version der API und ihre Vorgängerin.
- Der Server ignoriert unbekannte Felder im Rahmen der Anfrage, damit ein Rollback der API neuere Apps nicht abweist. Ein unbekanntes Feld eines Kommandos oder in `fields` macht dieses Kommando `invalid`. Das Backend wird deshalb immer vor der App-Version ausgeliefert, die ein neues Feld schickt.
- Das Gerät ignoriert Felder und Datentypen, die es nicht kennt (installierte Apps etwa `ownershipOffered` in `members`, das mit dem Besitzwechsel dazukam); der Server schickt ihm ohnehin nur die Datentypen aus `dataTypes`. Ein Datentyp muss mit Werten umgehen können, die seine Version der App nicht kennt, etwa einem neuen Schlüssel einer Aufzählung, und ein einzelner unlesbarer Datensatz macht nie die ganze Antwort unbrauchbar.
- Lernt die App mit einem Update neue Datentypen oder Felder, verwirft sie ihr Token und holt einmal den vollständigen Stand.

Werte sind Strings in camelCase, gleich in Vertrag, Datenbank und Doku:

| Feld | Werte | Reserviert, nie erzeugt | Unbekannter Wert |
| --- | --- | --- | --- |
| `kind` eines Kommandos | `create`, `setFields`, `delete` | Kommandoarten einzelner Datentypen | am Server `invalid` |
| `status` | `applied`, `ignored`, `rejected`, `alreadyProcessed`, `failed` | `accepted` | geschlossene Menge, kommt nicht vor |
| `reason` bei `rejected` | `noAccess`, `limitExceeded`, `invalid`, `clockAhead`, `tooOld` | `accountMayNotWrite` | am Gerät wie `invalid` |
| `cause` bei `ignored` | `lostToNewer`, `targetDeleted` | – | am Gerät wie `lostToNewer` |
| `role` eines Mitglieds | `owner`, `member` | `readOnly` | am Gerät hinnehmen |
| `state` eines Mitglieds | `active`, `former` | – | geschlossene Menge, kommt nicht vor |
| `kind` eines Bereichs | `personal`, `shoppingList`, in Tests `testBoard` | weitere geteilte Arten | kommt nicht vor: der Server schickt nur Bereiche, deren Wurzel-Datentyp in `dataTypes` steht |

Geschlossene Mengen kennt das Gerät samt ihrer reservierten Werte von Anfang an.

### Reserviert

- `status` `accepted`: Der Server hat das Kommando entgegengenommen, aber noch nicht verarbeitet, für eine spätere Warteschlange im Backend ([#140](https://github.com/Murmli/MurmliV2/issues/140)). Das Gerät behält es, zählt es nicht als Fehlversuch und sendet es später erneut, nach dem nächsten Anstoß, sonst mit dem regelmäßigen Abruf. Ein Kommando, das nur `accepted` ist, löst keine Runden ohne Pause aus.
- `hasMore`: „es gibt mehr“, für Antworten in Seiten. Bei `true` startet das Gerät sofort die nächste Runde.
- `reason` `accountMayNotWrite`: Konto darf nicht schreiben ([#133](https://github.com/Murmli/MurmliV2/issues/133)).
- `role` `readOnly`.
- Problemtyp `app-version-unsupported` mit 403: Die App sperrt sich bis zum Update. Wie die App ihre Version nennt und welche Versionen der Server ablehnt, entscheidet [#69](https://github.com/Murmli/MurmliV2/issues/69); bis dahin gibt es keinen Header dafür.
- Das Format-Byte des Tokens, für ein späteres anderes Format.

## Konfliktregeln

- **Je Feld gewinnt die spätere Zeit.** Der Server merkt sich je Feldgruppe den Zeitpunkt der letzten übernommenen Änderung und übernimmt eine Gruppe, wenn `time` mindestens so groß ist. Bei gleicher Zeit gewinnt also das später verarbeitete Kommando, so zählt bei zwei schnellen Aktionen desselben Geräts die zweite. Gruppen gewinnen einzeln: Ändert ein Gerät die Menge und ein anderes die Kategorie, bleiben beide. Ist mindestens eine Gruppe übernommen, ist das Ergebnis `applied` und diese Gruppen tragen danach `time`; sonst `ignored` mit `lostToNewer`. Eine Gruppe, die ein `create` nicht sendet, bekommt ihren Standard und gilt als nie geschrieben (Zeitpunkt Unix-Epoche): Jedes spätere Schreiben der Gruppe gewinnt, auch ein `create` mit älterer `time`, das nach ihm ankommt.
- **Löschen gewinnt immer**, ohne Blick auf die Zeit. Ein gelöschter Datensatz kommt nicht wieder, auch nicht mit derselben ID: Jedes spätere Kommando an ihn in seinem Bereich ist `ignored` mit `targetDeleted`, nach dem Aufräumen seiner Löschmarkierung weiter jedes `setFields` und `delete`; gegen ein erneutes Anlegen schützt dann, dass nur das ursprüngliche `create` die ID trägt und dieses `alreadyProcessed` oder `tooOld` ist ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)).
- **`create` auf eine vorhandene ID** im selben Bereich wirkt wie `setFields` mit allen gesendeten Gruppen; Felder, die nur beim Anlegen gelten, und die Angaben des Servers zum Anlegen (etwa `createdAt`) bleiben. Liegt die ID lebend oder mit Löschmarkierung in einem anderen Bereich: `noAccess`; ist die Löschmarkierung dort aufgeräumt, gilt die ID als unbekannt (Schritt 11, [Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)).
- **`setFields` und `delete` ohne Ziel:** Gibt es den Datensatz nicht oder nicht mehr, ist das Kommando `ignored` mit `targetDeleted`; es legt nie einen Datensatz an. Darauf beruht, dass alte Löschmarkierungen aufgeräumt werden dürfen.
- **Regeln eines Datentyps** können ein Kommando zusätzlich ignorieren (`lostToNewer`) oder ablehnen (vorhandener Grund).
- **Zeitpunkt:** Liegt `time` mehr als 5 Minuten nach der Uhr des Servers, lehnt er das Kommando als `clockAhead` ab; es verfällt mit Hinweis, statt zu warten. Liegt `time` mehr als 45 Tage davor, lehnt er es als `tooOld` ab: Wiederholungen erkennt er nur an gespeicherten Kommando-IDs, und eine ID räumt er erst auf, wenn ein erneut gesendetes übernommenes Kommando ohnehin `tooOld` wäre; ohne die Ablehnung legte ein spät erneut gesendetes `create` einen längst gelöschten Datensatz wieder an. Ist die ID noch gespeichert, gewinnt `alreadyProcessed`.
- **Der Server als Schreiber** nutzt dieselben Regeln mit seiner eigenen Uhr als `time`: Wiederholbarkeit, Werte und Grenzen, Regeln des Datentyps, Konfliktregeln, Löschen gewinnt, keine Wiederkehr, Versionen und Löschmarkierungen. Er schreibt im Namen eines Kontos, etwa beim Anlegen der ersten Liste, oder ohne Person, etwa beim Entfernen abgehakter Artikel, und darf Felder des Servers ohne Füllung setzen, außer Verweisen auf Personen. Prüfungen der Uhr, der Mitgliedschaft und der Rolle, Rate-Limits und später die Prüfung „Konto darf nicht schreiben ([#133](https://github.com/Murmli/MurmliV2/issues/133))“ entfallen, und eine Bedingung kann eine Änderung verwerfen (Schritt 14). Geräte erfahren seine Änderungen wie jede andere. Aufruf und Ergebnisse: [Server als Schreiber](#server-als-schreiber).

Reihenfolge der Entscheidung, nach den Prüfungen vor der Verarbeitung ([Ergebnisse](#ergebnisse)):

| Schritt | Lage | Ergebnis |
| --- | --- | --- |
| 1 | Kommando-ID schon verarbeitet | `alreadyProcessed` mit dem gespeicherten Ergebnis |
| 2 | `create` eines Wurzel-Datensatzes, Konto wird oder wurde gelöscht | die ganze Anfrage 410 |
| 3 | `create` eines Wurzel-Datensatzes, Bereich vorhanden | weiter als `setFields` auf den Wurzel-Datensatz, wenn das Konto den Bereich sieht, sonst `noAccess` |
| 4 | `create` eines Wurzel-Datensatzes, Bereich fehlt | an der Grenze eigener Bereiche `limitExceeded`, sonst neuer Bereich mit dem Absender als Besitzer |
| 5 | anderes Kommando, Bereich fehlt | `noAccess`, nichts entsteht |
| 6 | kein Zugriff: persönlicher Bereich eines anderen Kontos oder kein aktiver Mitgliedseintrag | `noAccess` |
| 7 | Datentyp gehört zu einer anderen Art von Bereich | `invalid`, erst nach dem Zugriff, damit ein fremder Bereich nichts verrät |
| 8 | Rolle reicht nicht; den Wurzel-Datensatz löscht nur der Besitzer | `noAccess` |
| 9 | Datensatz oder Löschmarkierung liegt in einem anderen Bereich | `noAccess`, dieselbe Antwort wie ohne Recht |
| 10 | Datensatz fehlt, Löschmarkierung in diesem Bereich | `ignored` mit `targetDeleted` |
| 11 | Datensatz fehlt, keine Löschmarkierung | `create`: neuer Datensatz; `setFields`, `delete`: `ignored` mit `targetDeleted` |
| 12 | neuer Datensatz an der Grenze je Bereich | `limitExceeded` |
| 13 | Konfliktregeln | übernommene Gruppen oder `ignored` mit `lostToNewer` |
| 14 | Bedingung einer Änderung des Servers nicht erfüllt, geprüft vor Schritt 13 am Datensatz ohne die Werte des Kommandos | `ignored` mit `lostToNewer` |
| 15 | Regeln des Datentyps | `ignored` oder `rejected` |
| 16 | Felder des Servers | gesetzt, etwa `changedBy` und `changedAt` |

## Einkaufsliste

Erster Datentyp ([#141](https://github.com/Murmli/MurmliV2/issues/141)). Jede Liste ist ein geteilter Bereich der Art `shoppingList`, ihr Wurzel-Datensatz ist die Liste selbst (`shoppingList`, ID gleich Bereichs-ID), ihre Artikel sind Datensätze vom Typ `shoppingListItem` im selben Bereich. Die Reihenfolge der Kategorien ist ein Einzel-Datensatz vom Typ `shoppingCategoryOrder` im persönlichen Bereich ([Datentypen](#datentypen)). In diesem Kapitel verweisen Zahlen in Klammern wie in den Issues auf Fragen im internen Fragenkatalog.

Im Code: die Entitäten `ShoppingList`, `ShoppingListItem` und `ShoppingCategoryOrder` in `Murmli.Backend.Data/ShoppingLists` (Schema `shopping`, Tabellen `lists`, `items` und `category_orders`), die Datentypen `ShoppingListType`, `ShoppingListItemType` und `ShoppingCategoryOrderType`, der Katalog `ShoppingCatalog`, die Beiträge `FirstShoppingListContributor` und `CheckedItemsCleanupContributor` und die Optionen `ShoppingListOptions` in `Murmli.Backend.Api/ShoppingLists`.

`shoppingList`:

| Feld | Rolle | Wert |
| --- | --- | --- |
| `name` | eigene Gruppe, Pflicht bei `create` | Text, 0 bis 100 UTF-16-Einheiten, leer erlaubt |

`shoppingListItem`:

| Feld | Rolle | Wert |
| --- | --- | --- |
| `name` | eigene Gruppe, Pflicht bei `create` | Text, 1 bis 256 UTF-16-Einheiten |
| `quantity` | Gruppe `amount` mit `unit` | Zahl über 0 bis `999999.999` mit höchstens 3 Nachkommastellen, oder `null` |
| `unit` | Gruppe `amount` mit `quantity` | Einheit aus dem Katalog oder `null`, unabhängig von `quantity` |
| `category` | eigene Gruppe, Pflicht bei `create` | Kategorie aus dem Katalog |
| `checked` | eigene Gruppe | `true` oder `false`, ohne Wert bei `create` `false` |
| `language` | nur bei `create`, Pflicht | 2 bis 3 Kleinbuchstaben von `a` bis `z`, sonst nichts (am Server `\A[a-z]{2,3}\z`; `^[a-z]{2,3}$` ließe in .NET einen Zeilenumbruch am Ende zu) |
| `freeText` | nur bei `create`, optional | `true` für einen Eintrag aus dem Eingabefeld ([Rohe Einträge](#rohe-einträge)), ohne Angabe `false` |
| `createdAt` | Feld des Servers | `time` des `create`, beim Server als Schreiber also seine Uhr |
| `changedAt` | Feld des Servers | `time` der letzten übernommenen Änderung, auch beim Anlegen, Abhaken und Herausnehmen des Hakens |
| `changedBy` | Feld des Servers | Mitglieds-ID der Person, die zuletzt geändert hat („zuletzt geändert von“), auch beim Anlegen, Abhaken und Herausnehmen des Hakens; `null`, wenn der Server den Artikel ohne Person angelegt hat |
| `aiPending` | Feld des Servers | `true`, solange die KI den Eintrag noch nicht bearbeitet hat und ihn noch bereinigen soll ([Rohe Einträge](#rohe-einträge)), sonst `false` |

- Als Angabe zur Person zeigen Geräte an einem Artikel nur „zuletzt geändert von“ (`changedBy`). Wer ihn angelegt hat, hält der Server zusätzlich intern fest, für eine Datenauskunft und das Entfernen der Daten einer Person ([#131](https://github.com/Murmli/MurmliV2/issues/131)), und schickt es nie an Geräte.
- `changedAt` und `changedBy` beschreiben immer dieselbe Änderung: Ändert der Server einen Artikel ohne Person, bleiben beide stehen.
- Abgehakte Artikel bleiben änderbar, die Einkaufsliste hat keine eigenen Regeln, die Kommandos ignorieren oder ablehnen.
- Kategorien (22) und Einheiten (11) sind feste Schlüssel in camelCase, festgelegt in `src/sync-cases/shopping/catalog.json` (`{ "categories": [...], "units": [...] }`, alphabetisch; die Reihenfolge hat keine Bedeutung). Der Server führt dieselben in `ShoppingCatalog`, die App übernimmt sie für die Kategorien und Einheiten aus [#80](https://github.com/Murmli/MurmliV2/issues/80). Bis zum ersten Live-Gang dürfen Schlüssel sich ändern ([Verträglichkeit](#verträglichkeit)), Daten mit alten Schlüsseln in Dev setzt dann ein Mensch zurück: Er löscht die Datenbank `murmli` und legt sie neu an oder löscht die betroffenen Konten. Die Datenbank löscht und erstellt er dabei nur über Azure (`az postgres flexible-server db delete` und `db create`), nie per `DROP DATABASE` und `CREATE DATABASE` mit der eigenen Rolle: Nur so gehört sie wieder `azure_pg_admin`, sonst darf `backend-identity` keine Schemas anlegen ([database.md](database.md#schemas)). Danach startet er `api` und `auth` neu (`az containerapp revision restart`), denn beide migrieren nur beim Start; jedes Konto beginnt neu, Produkte kommen mit dem nächsten Lauf von `product-import` zurück. Zeilen abgeglichener Tabellen ändert oder löscht er dafür nie direkt: Das umginge die Versionen ([Tragende Regel](#tragende-regel)), und Geräte behielten den alten Stand. Nach dem ersten Live-Gang kommen Schlüssel nur hinzu, nie werden sie umbenannt oder entfernt; eine neue Kategorie ist ein zusätzlicher Schlüssel in beiden.
- Erste Liste: Mit dem persönlichen Bereich legt der Server beim ersten Abgleich eines Kontos genau eine Liste an, auch wenn sich zwei Geräte gleichzeitig zum ersten Mal anmelden. Ihr Name ist leer, die App zeigt dafür einen übersetzten Standardnamen. Wer sie löscht, hat danach keine Liste, der Server legt keine neue an. Angelegt wird sie von `FirstShoppingListContributor` im Namen des Kontos ([Erster Abgleich eines Kontos](#erster-abgleich-eines-kontos)). Konten, deren persönlicher Bereich vor der Einkaufsliste am Server entstand, haben keine erste Liste; vor dem ersten Live-Gang hingenommen, ein solches Konto bekommt sie nach dem Löschen und erneuten Anmelden.
- Abgehakte Artikel entfernt der Server beim Aufräumen, sobald das Abhaken mehr als 30 Tage zurückliegt (`ShoppingLists:CheckedItemRetention`); maßgeblich ist die Ankunft des Abhakens am Server, nicht die Uhr des Geräts. Nimmt jemand den Haken vorher heraus, bleibt der Artikel. Geräte erfahren das wie jede Löschung. Die Ankunft hält die interne Spalte `checked_arrived_at`, nie an Geräte: Die Regel des Datentyps setzt sie auf die Uhr des Servers, wenn eine übernommene Gruppe `checked` den Artikel abhakt, und leert sie beim Herausnehmen des Hakens. `CheckedItemsCleanupContributor` löscht jeden Artikel, dessen Abhaken länger als `ShoppingLists:CheckedItemRetention` (`00:01:00` bis `3650.00:00:00`, sonst startet die API nicht) zurückliegt, als Server ohne Person (`SyncActor.System`) mit der Bedingung, dass er noch abgehakt ist und `checked_arrived_at` unverändert, geprüft unter der Sperre der Liste. So gewinnt ein Herausnehmen des Hakens, das während des Laufs ankommt.
- Eine Liste hat keine Notiz (33).
- Die Reihenfolge der Kategorien gilt je Person (123a) und ist kein Feld der Liste, sondern eine für alle Listen des Kontos, abgeglichen zwischen dessen Geräten (`shoppingCategoryOrder`, unten); mit dem Teilen bleibt sie persönlich.
- Der Bezug zu Rezepten kommt erst mit dem Übertragen von Rezeptzutaten auf die Liste (120).

| Aktion | Kommando | Regel |
| --- | --- | --- |
| Artikel hinzufügen | `create` | Fügen zwei Geräte dasselbe hinzu, entstehen zwei Artikel; ein abgehakter Artikel mit gleichem Namen bleibt; über 1.000 Artikel je Liste `limitExceeded`. |
| Eintrag aus dem Eingabefeld hinzufügen | `create` mit `freeText: true` | wie „Artikel hinzufügen“, der Eintrag trägt danach `aiPending` |
| Name, Menge und Einheit, Kategorie ändern | `setFields` | je Gruppe gewinnt die spätere Zeit; ein anderer Wert nimmt `aiPending` zurück |
| Abhaken, Haken herausnehmen, rückgängig machen | `setFields` mit `checked` | die spätere Zeit gewinnt; eine Mengenänderung berührt `checked` nie |
| Artikel löschen | `delete` | Löschen gewinnt, spätere Änderungen sind `ignored` mit `targetDeleted` |
| Abgehakte entfernen, Liste leeren | je Artikel, den das Gerät kennt, ein `delete` | Artikel, die das Gerät nicht kannte, bleiben; ein Sammelkommando gibt es nicht |
| Artikel ersetzen ([#90](https://github.com/Murmli/MurmliV2/issues/90)) | `delete` und `create` | Sache der App, der Server bleibt neutral |
| Liste anlegen | `create` der Liste | geht ohne Netz; über 42 eigene Listen `limitExceeded`, die Antwort meldet den Bereich als entfernt, das Gerät entfernt ihn mit Hinweis |
| Liste umbenennen | `setFields` mit `name` | die spätere Zeit gewinnt |
| Liste löschen | `delete` der Liste | nur der Besitzer; für alle weg |

`shoppingCategoryOrder` (Einzel-Datentyp im persönlichen Bereich, ID gleich der Bereichs-ID):

| Feld | Rolle | Wert |
| --- | --- | --- |
| `categories` | eigene Gruppe, Pflicht bei `create` | Liste von Kategorien aus dem Katalog, jede höchstens einmal; leer heißt Standardreihenfolge |

- Die zuletzt geschriebene Reihenfolge gewinnt als Ganzes, Reihenfolgen zweier Geräte vermischen sich nie. Felder des Servers hat der Datentyp nicht.
- Geräte zeigen Kategorien, die eine gespeicherte Reihenfolge nicht nennt (etwa eine neue Kategorie), an ihrer Position in der Standardreihenfolge und behalten beim Umsortieren Kategorien, die sie nicht kennen, in der Liste. Eine Kategorie, die der Server nicht kennt, macht das Kommando `invalid`; eine neue Kategorie kommt deshalb wie jeder Schlüssel zuerst in den Server ([Verträglichkeit](#verträglichkeit)).
- Der Datensatz verschwindet nur mit dem persönlichen Bereich bei der [Kontolöschung](#kontolöschung).

| Aktion | Kommando | Regel |
| --- | --- | --- |
| Kategorien sortieren | `create` mit `categories`, wenn es noch keine Reihenfolge gibt, sonst `setFields` | die spätere Zeit gewinnt; legen zwei Geräte die erste Reihenfolge ohne Netz an, wirkt das zweite `create` wie `setFields` |
| Standard wiederherstellen | `create` oder `setFields` mit leerem `categories` | nie `delete` (`invalid`) |

### Rohe Einträge

Ein Eintrag aus dem Eingabefeld steht zuerst roh auf der Liste, mit dem eingegebenen Text als Namen ([#276](https://github.com/Murmli/MurmliV2/issues/276)). Noch nicht gebaut: das Bereinigen durch die KI, bis dahin bleibt `aiPending` an einem solchen Eintrag stehen, bis ihn jemand ändert. Der Satz entfällt mit dem Bereinigen.

- Roh ist ein Artikel, solange er `aiPending` trägt, erkannt nur an `freeText` beim Anlegen, nie an seiner Form. Die Regel des Datentyps (`ShoppingListItemType.Evaluate`) setzt `aiPending` einmal, wenn ein `create` mit `freeText: true` ankommt, und nimmt es zurück, sobald sich Name, Menge, Einheit oder Kategorie ändern; der Server als Schreiber darf es nur zurücknehmen. Danach kommt es an diesem Artikel nie wieder, gleich was jemand mit ihm macht.
- Abhaken und Zurückholen ändern `aiPending` nicht, ebenso wenig ein erneut gesendeter gleicher Wert (ein wiederholtes `create` sendet alle Werte noch einmal) oder eine Änderung, die gegen eine neuere verliert.
- Ein Gerät kann `aiPending` nicht senden, auch nicht `freeText` in einem `setFields`: Das Kommando ist `rejected` mit `invalid`.
- Die Ankunft des Eintrags am Server hält die interne Spalte `free_text_arrived_at`, nie an Geräte: `createdAt` ist die Zeit des Geräts und sagt nichts über die Reihenfolge am Server.

Regeln für die App, noch nicht gebaut (die App sendet `freeText` noch nicht und zeigt `aiPending` nicht an; entfällt mit [#279](https://github.com/Murmli/MurmliV2/issues/279)):

1. `freeText: true` sendet sie nur für Text aus dem Eingabefeld, nie für andere Artikel.
2. Ein wiederhergestellter Artikel ist ein neues `create`. `freeText: true` trägt es nur, wenn der gelöschte Eintrag noch `aiPending` hatte und auf dem Gerät keine Änderung an seinem Namen, seiner Menge, seiner Einheit oder seiner Kategorie mehr wartete. Sonst ginge ein ohne Netz geänderter, gelöschter und wiederhergestellter Eintrag als roh an den Server.
3. `aiPending` ändert sie nie selbst, auch nicht nach einer eigenen Änderung: Die Markierung verschwindet, wenn der Server sie zurücknimmt.
4. Eine App, die `freeText` sendet, braucht eine API, die das Feld kennt, auch nach einem Rollback: Eine ältere lehnt das `create` als `invalid` ab, und die App entfernt den Eintrag samt dem eingegebenen Text ([Verträglichkeit](#verträglichkeit)).

### Einkaufsliste in der App

Die Daten- und die Logikschicht der neuen Einkaufsliste bestehen gegen den unveränderten Vertrag der [Einkaufsliste](#einkaufsliste) ([#238](https://github.com/Murmli/MurmliV2/issues/238), [#240](https://github.com/Murmli/MurmliV2/issues/240), Epic [#210](https://github.com/Murmli/MurmliV2/issues/210)). Die App trägt die Datentypen `shoppingList`, `shoppingListItem` und `shoppingCategoryOrder` ein (`src/app/lib/app/features/shopping_list/sync/`), die Tabellen stehen in `tables/shopping_list_tables.dart` (Schema-Version 7, [app.md](app.md#schema-versionen)). Änderungen des Nutzers laufen nur über die Repositories unter `src/app/lib/app/features/shopping_list/data/`, jede Aktion in einem `SyncCore.write` (Stände vom Server schreiben die Datentypen). Die Logikschicht unter `src/app/lib/app/features/shopping_list/providers/` ruft sie auf und stellt den Zustand des Bildschirms, die Auswahl der Listen, die geöffnete Liste mit ihrem Hinweis, Ergebnisse der Schreibaktionen über `guardShoppingWrite`, die Warteschlange für Freitext mit austauschbarem Parser und die Vorschau des Aufräumens bereit; die Widgets unter `widgets/` verbinden die Views unter `views/` mit ihr und bilden den Tab „Liste“ ([app.md](app.md#einkaufsliste)). Die Bezeichnung eines Bereichs für den Hinweis `removedScope` (`scopeLabel` des Datentyps `shoppingList`) ist der Name der Liste, bei leerem Namen `null`. Die lokale Tabelle `shopping_list_item_recipes` (Rezept-Verknüpfung eines Artikels) geht nie durch den Kern und nie zum Server.

- Listen lesen: `watchLists` liefert jede Liste mit der Zahl ihrer offenen (nicht abgehakten) Artikel und der Angabe, ob sie eigen ist (kein eigener Mitgliedseintrag oder Rolle `owner`), sortiert nach `compareListNames` (ohne Groß-/Kleinschreibung, Umlaute und Akzente unter dem Grundbuchstaben, bei Gleichstand nach Schreibweise, dann nach ID) und meldet sich auch, wenn sich die Mitglieder oder Artikel ändern; `watchList` liefert eine Liste nach ID, `null`, wenn sie fehlt.
- Listen schreiben: Der Name wird getrimmt und mit 1 bis 100 UTF-16-Einheiten vor dem Schreiben geprüft, sodass kein Kommando entsteht, das der Server ablehnt (der Vertrag erlaubt dort einen leeren Namen, die App legt und benennt keine Liste ohne Namen). Eigene Listen zählt `createList` in derselben `SyncCore.write`-Transaktion gegen die Grenze von 42 aus [Grenzen](#grenzen): Listen, in denen das Konto nur Mitglied ist, zählen nicht, auf diesem Gerät angelegte zählen ohne Mitgliedseintrag. Umbenennen auf den gleichen getrimmten Namen sowie Umbenennen und Löschen einer Liste, die lokal fehlt, erzeugen kein Kommando und keinen Fehler. Gelöscht wird nur eine eigene Liste (Zeile „Liste löschen“ der Tabelle der Aktionen), sonst wirft `deleteList` `ShoppingListNotOwnedException` ohne Kommando und ohne lokale Änderung; eine gelöschte Liste verschwindet mit ihren Artikeln und ihrem Bereich sofort lokal.
- Fehler: `withShoppingListLimits` bildet `SyncLimitExceededException` nach Datentyp und Feld auf `ShoppingListLimit` ab (Name der Liste auf `listNameTooLong`, Name und Menge eines Artikels auf `itemNameTooLong` und `quantityOutOfRange`, jedes andere Feld auf `invalidValue`); die Fehler der Repositories tragen nie einen Wert, auch keinen Namen. `SyncNotReadyException` geht unverändert durch: Vor dem ersten abgeschlossenen Abgleich wirft jedes Schreiben der drei Repositories sie, bevor es die Eingabe prüft, auch bei leerer Eingabe (`addItems` ohne Entwürfe, `deleteItems` und `deleteCheckedItems` ohne IDs) und bei ungültigem Namen oder ungültiger Menge. Danach erzeugt leere Eingabe weder ein Kommando noch einen Fehler.
- Artikel lesen: `ShoppingItemRepository.watchItems` liefert die Artikel einer Liste nach `created_at`, dann `id` (aus SQL), jeden mit seiner Rezept-Verknüpfung oder `null`. Eine unbekannte Kategorie liest sich als „Verschiedenes“, eine unbekannte Einheit als ohne Einheit, die gespeicherten Schlüssel bleiben. Das Lesemodell trägt den gespeicherten Einheiten-Schlüssel als `unitKey`, auch einen unbekannten, damit eine Bearbeitung ihn unverändert zurückgeben kann; `createdAt` und `changedAt` sind UTC und nie leer (beide Spalten `NOT NULL`): Ein Datensatz des Servers ohne eine der beiden Zeiten ist unlesbar und wird wie jeder unlesbare Datensatz übersprungen ([Telemetrie der App](#telemetrie-der-app)). `changedBy` kommt nur vom Server.
- Artikel hinzufügen: `addItems` nimmt einen oder mehrere Entwürfe und die Sprache als Parameter des Aufrufers (Repositories lesen nie `LocaleSettings`) und schreibt alle in einer `SyncCore.write`-Transaktion oder keinen. Jeder Entwurf ist ein eigener Artikel mit einer ID aus `newUuid()`, auch bei gleichem Namen (nie zusammengeführt); `createdAt` und `changedAt` sind die Zeit des Kommandos. Vor dem Schreiben gelten die Grenzen aus [Grenzen](#grenzen) und dem Vertrag der [Einkaufsliste](#einkaufsliste): Name getrimmt mit 1 bis 256 UTF-16-Einheiten, Menge auf 3 Nachkommastellen gerundet und über 0 bis `999999.999` oder leer, Artikel je Liste einschließlich abgehakter höchstens 1.000 (vorhandene plus neue, in derselben Transaktion gezählt), eine Liste, die lokal fehlt, als `ShoppingListUnavailableException`. Menge und Einheit sind voneinander unabhängig, eine Einheit ohne Menge und eine Menge ohne Einheit bleiben erhalten; das Kommando trägt immer beide Schlüssel der Gruppe `amount`, denn ein fehlender Schlüssel macht die Gruppe unvollständig.
- Artikel ändern: `updateItem` bekommt den Artikel, mit dem der Editor geöffnet wurde, und die Werte beim Speichern; es sendet nur die Gruppen (Name; Menge und Einheit zusammen; Kategorie), die die Person gegenüber diesem Artikel geändert hat und die sich vom gespeicherten Artikel unterscheiden, ohne Änderung kein Kommando, und lässt Erstellzeit und Rezept-Verknüpfung stehen. Eine Gruppe, die ein Abgleich änderte, während Editor oder Artikelmenü offen waren, bleibt deshalb stehen, solange die Person sie nicht auch ändert. Verworfen: nur mit dem gespeicherten Artikel vergleichen (das schrieb die alten Werte des Editors über eine neuere Gruppe vom Server zurück, für alle Mitglieder der Liste) und die unberührte Hälfte der Gruppe Menge und Einheit aus dem gespeicherten Artikel nehmen (eine Kombination, die niemand eingegeben hat; Gruppen gewinnen oder verlieren nur gemeinsam). Der Editor öffnet mit dem Artikel, wie er beim Öffnen gespeichert ist, auch aus dem Artikelmenü. Die Einheit kommt als Schlüssel: der beim Öffnen, wenn die Person sie nicht angefasst hat, der einer gewählten Einheit oder `null` für ausdrücklich keine. Eine unbekannte Kategorie oder Einheit bleibt gespeichert, bis die Person genau diese Gruppe ändert. Ändert sie nur die Menge, geht der Einheiten-Schlüssel vom Öffnen unverändert mit, auch einer, den diese Version nicht kennt (der Vertrag verlangt die ganze Gruppe), sodass eine Einheit aus einem neueren Katalog für alle Mitglieder bleibt. Jeden anderen unbekannten Einheiten-Schlüssel weist `updateItem` mit `invalidValue` ab, bevor ein Kommando entsteht: `checkLimits` des Datentyps lässt einen unbekannten Schlüssel in `setFields` zu, weil es den gespeicherten Datensatz nicht sieht, den Vergleich mit dem Schlüssel beim Öffnen macht das Repository, den mit dem gespeicherten Artikel in derselben `SyncCore.write`-Transaktion.
- Abhaken und Löschen: `setChecked` sendet für einen bekannten Artikel immer `checked`, auch wenn der Wert schon gilt. `deleteItems` sendet je bekanntem Artikel ein `delete` (auch zum Leeren einer Liste, ein Kommando für die ganze Liste gibt es nicht) und entfernt ihn samt Rezept-Verknüpfung sofort lokal; unbekannte IDs überspringt es. `deleteCheckedItems` (zum Entfernen abgehakter Artikel) macht dasselbe nur für Artikel, die beim Schreiben noch abgehakt sind, und überspringt die übrigen IDs. Ändern, Abhaken und Löschen eines Artikels, der lokal fehlt, erzeugen weder ein Kommando noch einen Fehler. Mit `hold` halten `setChecked`, `deleteItems` und `deleteCheckedItems` ihre Kommandos zurück und liefern sie mit den Artikeln, wie sie im selben Schreiben vor der Änderung gelesen wurden (`HeldShoppingWrite`); `withdraw` nimmt sie damit zurück, ein gelöschter Artikel kommt mit seiner ID und seiner Rezept-Verknüpfung wieder, ein noch vorhandener bekommt nur `checked`, `changedAt` und `changedBy` von vorher, damit Gruppen, die eine Antwort inzwischen geändert hat, bleiben. Fehlt die Liste eines gelöschten Artikels inzwischen, wirft es `ShoppingListUnavailableException` ohne Änderung. Wann die Oberfläche hält, steht in [app.md](app.md#entscheidungen).
- Rezept-Verknüpfung: Eine lokale 1:1-Zeile (`shopping_list_item_recipes`), die nur `addItems` für einen Entwurf mit `RecipeLink` in derselben `SyncCore.write`-Transaktion wie das `create` des Artikels schreibt und die nie Teil eines Kommandos ist. ID und Name des Rezepts stehen unverändert darin, ohne Trimmen, Falten oder Längengrenze. Bearbeiten und ein Datensatz des Servers lassen sie stehen; ein vollständiger Stand behält sie für die Artikel, die er enthält, und entfernt sie mit den Artikeln, die er nicht mehr enthält. Bewusst hingenommene Grenze: Trifft ein vollständiger Stand ein, bevor der Server das `create` eines Artikels mit Verknüpfung verarbeitet hat, entfernt er den Artikel samt Verknüpfung, und `reapplyQueuedCommands` legt den Artikel ohne Verknüpfung wieder an. Verknüpfungen schreiben nur die Beispielartikel des Abschnitts „Entwicklung“ im Optionsmenü (einige Gulasch-Zutaten mit lokalem Rezept-Link, nur hinter `shoppingDebugToolsProvider`, [app.md](app.md#einkaufsliste)); die Rezeptübernahme gibt es noch nicht und entscheidet die Grenze neu.
- Reihenfolge der Kategorien: `ShoppingCategoryOrderRepository` liest und schreibt eine Reihenfolge je Konto für alle Listen, den Datensatz `shoppingCategoryOrder` im persönlichen Bereich (ID gleich der Bereichs-ID). `watchCategoryOrder` liefert immer die 22 Kategorien, aufgelöst durch `resolveCategoryOrder`: unbekannte und doppelte Schlüssel übersprungen, eine fehlende Kategorie direkt nach ihrem Standard-Vorgänger, ohne gespeicherten Datensatz und vor dem ersten Abgleich die Standardreihenfolge. Ändern geht erst nach dem ersten Abgleich (`SyncNotReadyException` davor, auch beim Zurücksetzen). `setCategoryOrder` nimmt nur eine Reihenfolge an, die jede der 22 Kategorien genau einmal nennt; eine unvollständige Reihenfolge oder eine mit doppelter Kategorie weist es mit `ShoppingListLimitExceededException` (`invalidValue`) ab, ohne Kommando und ohne lokale Änderung. Vor dem ersten Abgleich wirft es auch für eine solche Reihenfolge `SyncNotReadyException`. Die erste Änderung legt den Datensatz per `create` an, spätere senden per `setFields` die ganze Reihenfolge, mit den Schlüsseln, die diese Version nicht kennt, an ihrer Stelle (`categoryKeysForStorage`). „Standard wiederherstellen“ (`resetCategoryOrder`) sendet ausdrücklich eine leere Liste und nie ein `delete`. Kein Kommando entsteht für eine unveränderte Reihenfolge (gleich der aufgelösten gespeicherten, ohne Datensatz gleich der Standardreihenfolge) und für ein Zurücksetzen ohne Datensatz oder mit gespeicherter leerer Liste, weil dort schon der Standard gilt.
- Zustand des Bildschirms: `shoppingListScreenStateProvider` setzt Listen, Artikel der geöffneten Liste, Kategorie-Reihenfolge und `CheckedSectionExpanded` mit der reinen Funktion `buildShoppingListScreenState` zusammen. Der Zustand ist lädt (vor dem ersten Abgleich, ohne Konto oder solange Artikel und Reihenfolge fehlen), keine Liste oder geöffnete Liste mit Name, Angabe ob eigen, den offenen Artikeln je Kategorie in der Reihenfolge des Kontos (nur Kategorien mit offenen Artikeln), den abgehakten Artikeln mit der letzten Änderung zuerst und den Zahlen (offene, abgehakte, alle). „Abgehakt“ ist für alle Listen des Geräts ein- oder ausgeklappt (Schlüssel `shopping_list_checked_expanded`), anfangs aufgeklappt. `shoppingListChoicesProvider` liefert die Listen nach Name, die geöffnete und `canCreateList` (weniger als 42 eigene Listen), solange der erste Abgleich fehlt `null`.
- Geöffnete Liste und Hinweis: `OpenedShoppingList` startet mit der gemerkten Liste (`last_opened_shopping_list_id`), wenn es sie noch gibt, sonst mit der ersten nach Name, ohne diese Wahl zu speichern; `open` und `createList` speichern die Liste; `open` mit einer ID, die nicht unter den geladenen Listen ist (auch vor dem ersten Abgleich), ändert nichts und speichert nichts. Verschwindet die geöffnete Liste von außen (Mitgliedschaft beendet, auf einem anderen Gerät gelöscht), öffnet der Provider die Nachbarliste unter den verbliebenen und setzt `notice` (ID und Name der verschwundenen Liste), bis `acknowledgeNotice` oder `open` ihn löscht; den Hinweis `removedScope` des Kerns zu dieser Liste löscht `useVanishedListSwitcher` beim Öffnen der Listenauswahl (`dismissRemovedScopeNotice`), alle übrigen Hinweise des Kerns liefert `ShoppingSyncNotices`; das eigene `deleteList` der geöffneten Liste öffnet die Nachbarliste ohne Hinweis. Beim Abmelden und beim Wechsel des Kontos wird die Auswahl zurückgesetzt, ohne Hinweis: Die Daten des alten Kontos zählen nicht als verschwundene Liste, auch wenn sie erst nach dem Wechsel gelöscht werden. Ergebnisse (`ShoppingWriteResult`: `written`, `limitExceeded` mit `ShoppingListLimit`, `notReady`, `listUnavailable`) entstehen nur in `guardShoppingWrite`, das genau diese drei Fehler der Repositories abbildet.
- Freitext: `ShoppingItemEntry.submit` trimmt, tut bei leerem Text nichts (`null`), weist Text über 256 UTF-16-Einheiten mit `limitExceeded(itemNameTooLong)` ab, ohne den Parser zu rufen, und stellt sonst einen wartenden Eintrag (`PendingShoppingEntry`) in den Zustand. Die Einträge laufen in einer Warteschlange nacheinander: `ShoppingItemParser.parse(text, language:)` liefert einen oder mehrere Entwürfe, `addItems` schreibt sie; scheitert der Parser (auch mit einem `Error`) oder liefert er nichts, wird der Text ein Artikel in „Verschiedenes“. Der Parser läuft nie innerhalb von `SyncCore.write`. Bis zum echten Parser ([#83](https://github.com/Murmli/MurmliV2/issues/83)) liegt hinter `shoppingItemParserProvider` ein Mock mit 900 ms Antwortzeit; ein Wechsel des Kontos verwirft wartende und laufende Einträge mit `notReady`. Das Log nennt nur den Typ des Fehlers, nie den Text.
- Aufräumen: `cleanupItemsOf` liest aus dem Zustand des Bildschirms die Artikel in der Reihenfolge der Anzeige, alle (`CleanupScope.all`) oder nur die abgehakten (`CleanupScope.checkedOnly`). „Liste leeren“ bildet daraus per `buildCleanupPreview` die Vorschau der Nachfrage (die IDs und, bei höchstens drei Artikeln, deren Namen; ohne Artikel gibt es keine Vorschau) und löscht nach der Bestätigung per `ShoppingItemActions.delete` (`deleteItems`) genau deren IDs. „Abgehakte entfernen“ im Optionsmenü und im Hinweis „Alles erledigt“ fragen nicht nach (`removeCheckedItemsWithUndo`) und löschen per `ShoppingItemActions.deleteChecked` (`deleteCheckedItems`) nur die IDs, deren Artikel in derselben `SyncCore.write`-Transaktion noch abgehakt ist. Ein Artikel, dessen Haken jemand dazwischen herausnimmt, bleibt so stehen; ein seitdem abgehakter Artikel bleibt ebenfalls, weil er nicht unter den gelesenen steht. Ein eigenes Kommando für die Liste gibt es nicht.

- Letzter Stand mit der alten Liste: das Tag `shopping-list-before-rip-out`.
- Update auf Schema-Version 7: Wartende Kommandos der Liste aus einem älteren Stand der App bleiben in der Warteschlange und gehen unverändert an den Server; sie wirken nach dem vollständigen Stand wieder. Kommandos, die ein Build der Schema-Version 6 verworfen hat, und die Rezeptanteile der Schema-Version 5 kommen nicht zurück. Bis zur ersten Runde nach dem Update wirft jedes Schreiben eine `SyncNotReadyException`, weil die Version `first_sync_completed` zurücksetzt.
- Token: Der Sprung auf Schema-Version 7 verwirft das Token (`_discardSyncToken`), damit die erste Runde danach den vollständigen Stand mit allen Listen holt; mit dem alten Token kämen nur Änderungen seit dem Token, und die Listen blieben auf dem Gerät leer. Ein neuer Datentyp mit eigenen Tabellen kommt deshalb nur zusammen mit einer neuen Schema-Version.

### Abgleich lokal ausprobieren

1. `aspire run` mit den User-Secrets `Parameters:better-auth-secret` und `Parameters:auth-service-key` des AppHost und Node aus `src/auth/.nvmrc` auf dem PATH ([AGENTS.md](../src/backend/AGENTS.md#aspire-und-azure)).
2. Lokal legt `auth` beim Start das Konto `test@murmli.de` mit Passwort `password` an ([authentication.md](authentication.md#nutzer-anlegen)). Weitere Konten nur gegen das lokale Postgres: in `src/auth` `npm run create-user -- <email> <name>` mit den Umgebungsvariablen der Ressource `auth` aus dem Aspire-Dashboard.
3. Zwei Android-Emulatoren starten und auf beiden `fvm flutter run --flavor local -d <emulator-id>` ausführen. `local` meldet nur per E-Mail und Passwort an und erreicht API und `auth` des Hosts über `10.0.2.2:5020` bzw. `10.0.2.2:5021` ([app.md](app.md#flavors)).
4. Auf beiden Emulatoren mit demselben Konto anmelden. Nach dem ersten Abgleich gelten auf beiden dieselben Einstellungen des Kontos; ändert ein Gerät auf der Seite „Konto“ die Sprache oder in den Einstellungen die Fehlerberichte, übernimmt das andere die Änderung mit seiner nächsten Runde (nach einem Schreiben sofort auf dem schreibenden Gerät, auf dem anderen spätestens nach dem Abfrageintervall). Eine Liste mit Beispielartikeln oder bis zur Grenze von 1.000 Artikeln füllt der Abschnitt „Entwicklung“ im Optionsmenü des Tabs „Liste“ (Flavors `local` und `development`).

Für schnellere Versuche lässt sich `Sync:PollIntervalSeconds` lokal in `src/backend/Murmli.Backend.Api.Host/appsettings.Development.json` senken (Standard 60 Sekunden), die App übernimmt den Wert aus der nächsten Antwort.

## Einstellungen des Kontos

Einstellungen, die je Konto zwischen dessen Geräten abgeglichen werden ([#195](https://github.com/Murmli/MurmliV2/issues/195)): ein Einzel-Datensatz vom Typ `accountSettings` im persönlichen Bereich (ID gleich der Bereichs-ID, [Datentypen](#datentypen)). Mit geteilten Bereichen wird er nie geteilt.

Im Code: die Entität `AccountSettings` in `Murmli.Backend.Data/Accounts` (Schema `accounts`, Tabelle `settings`), der Datentyp `AccountSettingsType` und der Katalog `AccountSettingsCatalog` in `Murmli.Backend.Api/Accounts`; `AccountSettingsCatalog` spiegelt `src/sync-cases/account/settings.json`.

| Feld | Rolle | Wert |
| --- | --- | --- |
| `language` | eigene Gruppe | `system`, `german`, `english` oder `null` |
| `sendErrorReports` | eigene Gruppe | `true`, `false` oder `null` |

- Jede Einstellung ist eine eigene Gruppe und gewinnt für sich: Ändern zwei Geräte verschiedene Einstellungen, bleiben beide; ändern sie dieselbe, gewinnt die spätere Zeit. Weitere Einstellungen kommen als weitere Gruppen dazu. Felder des Servers hat der Datentyp nicht.
- `null` heißt „im Konto noch nicht gesetzt“, auch für `sendErrorReports`; kein Feld ist Pflicht bei `create`, eine nicht gesendete Einstellung bleibt `null` und verliert gegen jedes Schreiben ([Konfliktregeln](#konfliktregeln)). `system` ist ein eigener Wert und wird abgeglichen, jedes Gerät nutzt dann seine Systemsprache. Eine Sprache, die der Server nicht kennt, macht das Kommando `invalid`; eine neue Sprache kommt deshalb wie jeder Schlüssel zuerst in den Server ([Verträglichkeit](#verträglichkeit)). `null` von einem Gerät nimmt der Server an, eine eigene Regel dagegen gibt es nicht.
- Der Datensatz wird nie gelöscht (`delete` ist `invalid`) und verschwindet nur mit dem persönlichen Bereich bei der [Kontolöschung](#kontolöschung).

| Aktion | Kommando | Regel |
| --- | --- | --- |
| Einstellung ändern | `create` nur mit dieser Einstellung, wenn es noch keinen Datensatz gibt, sonst `setFields` nur mit ihr | die spätere Zeit gewinnt je Einstellung; legen zwei Geräte den Datensatz ohne Netz an, wirkt das zweite `create` wie `setFields`, nicht gesendete Einstellungen bleiben unberührt |
| Zurücksetzen | – | nie `delete` (`invalid`) |

### Einstellungen in der App

Der Datentyp `AccountSettingsDataType` liegt in `src/app/lib/app/features/settings/sync/`, die Tabellen in `tables/account_settings_tables.dart` ([app.md](app.md#lokale-datenbank)): `account_settings` (eine Zeile mit `scope_id` des persönlichen Bereichs, `language` als Schlüssel, auch unbekannter, und `send_error_reports`, beide `NULL` für nicht gesetzt) und `account_settings_reconciliations` (lokale Marke mit `id` 1: Die Werte des Geräts sind nach dieser Anmeldung ins Konto übernommen). Geschrieben wird nur über `AccountSettingsRepository`, jede Aktion in einem `SyncCore.write`.

- Die App liest Sprache und Fehlerberichte weiter aus den Einstellungen des Geräts (`SelectedAppLanguage`, `CrashReporting`, SharedPreferences): Sie gelten vor der Anmeldung und ohne Netz, und das Gerät behält nach Abmelden und Kontolöschung die zuletzt gültigen Werte. Der Datensatz des Kontos gleicht sie nur ab.
- `AccountSettingsSync` (gestartet in `main.dart` nach dem Kern) ist der einzige Aufrufer von `SelectedAppLanguage.select` und `CrashReporting.setEnabled`. Es führt alles nacheinander aus (eine Kette von Futures): Änderungen der Oberfläche (`setLanguage`, `setSendErrorReports`: erst ins Konto, vor dem ersten Abgleich nur auf dem Gerät, dann aufs Gerät) und den Abgleich mit dem Konto, den der erste abgeschlossene Abgleich und jede Änderung der Tabellen auslösen (mehrere Auslöser während eines Laufs ergeben einen weiteren). Jeder Lauf liest die aktuelle Zeile, eine veraltete Meldung macht deshalb keine neuere Änderung des Nutzers rückgängig.
- Übernahme beim ersten Abgleich nach jeder Anmeldung (`reconcileAndRead`, ohne Marke): Hat das Konto keine Sprache und das Gerät nicht „System“, geht die Sprache des Geräts ins Konto. Für die Fehlerberichte zählt nur die gespeicherte Wahl des Geräts (`CrashReporting.storedChoice`), nicht der Standard „aus“: Hat das Gerät sie abgeschaltet und das Konto nicht „aus“, wird das Konto „aus“; hat es sie eingeschaltet und das Konto keinen Wert, wird das Konto „an“; hat es keine Wahl, schreibt es dazu nichts. Alles in einem Kommando (`create` mit den gewählten Einstellungen ohne Datensatz, sonst `setFields` nur mit ihnen, ohne Wahl keines) und mit der Marke in derselben Transaktion. Danach gelten die Werte des Kontos auf dem Gerät, das sie als eigene Wahl speichert; ohne Wert im Konto bleibt das Gerät unverändert. Weil das Abmelden alle Tabellen leert, läuft die Übernahme genau einmal je Anmeldung.
- Ändern: `create` nur mit der geänderten Einstellung ohne Datensatz, sonst `setFields` nur mit ihr, ohne Änderung keines, nie `delete`.
- Eine Sprache, die die App nicht kennt, ändert das Gerät nicht, sie bleibt in der Tabelle.

## Anzeigename des Kontos

Den Anzeigenamen eines Kontos ([authentication.md](authentication.md#datenmodell)) bekommen dessen Geräte über den Abgleich ([#146](https://github.com/Murmli/MurmliV2/issues/146)), damit sie ihn ohne Netz zeigen und ein zweites Gerät ihn kennt: ein Einzel-Datensatz vom Typ `accountProfile` im persönlichen Bereich (ID gleich der Bereichs-ID, [Datentypen](#datentypen)). Maßgeblich bleibt `identity.users`, der Datensatz spiegelt den Namen nur. Mit geteilten Bereichen wird er nie geteilt, dort tragen die Mitgliedseinträge den Namen ([Bereiche und Mitglieder](#bereiche-und-mitglieder)).

Im Code: die Entität `AccountProfile` in `Murmli.Backend.Data/Accounts` (Schema `accounts`, Tabelle `profiles`), der Datentyp `AccountProfileType` und der Beitrag `AccountProfileNameContributor` in `Murmli.Backend.Api/Accounts`.

| Feld | Rolle | Wert |
| --- | --- | --- |
| `displayName` | Feld des Servers, an Geräte | Anzeigename des Kontos, Text bis 40 UTF-16-Einheiten |
| `displayNameConfirmed` | Feld des Servers, an Geräte | `true`, sobald der Name bestätigt ist (`display_name_confirmed_at` gesetzt), sonst `false` |

- Nur der Server schreibt ihn (`WrittenOnlyByServer()`): Jedes Kommando eines Geräts auf ihn ist `rejected` mit `invalid`. Gruppen hat der Datentyp nicht, jedes Schreiben des Servers setzt beide Felder.
- Der Kern schreibt ihn über den einen `ISyncAccountNameContributor` (`AddSyncAccountNameContributor<T>()`, beim Start geprüft: genau einer registriert), dessen `CreateCommand(SyncAccountName)` das Kommando des Servers im Namen des Kontos baut (`create`, auf den vorhandenen Datensatz wie `setFields`). Er schreibt ihn in der Transaktion, die den Namen liest oder setzt, und erhöht dabei wie bei jeder Änderung die Version des persönlichen Bereichs:
  - beim ersten Abgleich mit dem Namen, den er nach dem Anlegen des persönlichen Bereichs liest ([Erster Abgleich eines Kontos](#erster-abgleich-eines-kontos)),
  - bei der Vergabe eines Namens an ein Konto ohne Namen (`EnsureDisplayNameAsync`), wenn der persönliche Bereich schon besteht, unter dessen Sperre,
  - beim Setzen und Bestätigen durch den Nutzer (`ChangeDisplayNameAsync`, aufgerufen von `PUT /v1/users/me/display-name`, [api.md](api.md#anzeigename)), unter der Sperre des persönlichen Bereichs, den es vorher anlegt, falls er fehlt (wie der erste Abgleich, samt dessen Beiträgen); so überschreibt kein späteres Anlegen das Profil. Ein unveränderter, schon bestätigter Name schreibt nichts.
- Ist das Ergebnis bei Vergabe oder Änderung nicht `applied`, wirft der Kern eine `InvalidOperationException` (ohne den Namen), und die Transaktion rollt zurück.
- Konten, deren persönlicher Bereich vor dem Profil entstand, hatten noch keinen Namen und bekommen ihn samt Datensatz bei ihrer nächsten Anfrage. Legt eine überlappende alte Revision den persönlichen Bereich eines Kontos an, das die neue schon benannt hat, fehlt diesem Konto der Datensatz, bis der Nutzer den Namen setzt oder bestätigt (hingenommen).
- `ChangeDisplayNameAsync` liefert `SyncDisplayNameChange` mit `Changed` (anderer Name, zählt gegen `Sync:MaxDisplayNameChangesPerDay` je UTC-Tag und bestätigt), `Confirmed` (unveränderter Name, nur bestätigt, zählt nicht), `LimitReached` (mit `NextChangeAt`, der nächsten Mitternacht UTC, nichts geschrieben) oder `AccountGone` (kein Konto oder die Löschung hat begonnen). Den Namen bekommt es von der API schon geprüft und normalisiert. Nach `Changed` und `Confirmed` übernimmt es den Namen in die Mitgliedseinträge ([Bereiche und Mitglieder](#bereiche-und-mitglieder)). Die Uhr liest es vor der Sperre des persönlichen Bereichs; steht in `identity.users` schon ein späterer Tag, weil eine gleichzeitige Änderung nach Mitternacht UTC gezählt hat, zählt es auf diesen Tag, auch für `NextChangeAt`. Die Execution Strategy wiederholt nach einem unklaren Commit die ganze Einheit, die dann den gesetzten Namen findet und mit `Confirmed` antwortet, ohne erneut zu zählen.
- Der Datensatz wird nie gelöscht und verschwindet nur mit dem persönlichen Bereich bei der [Kontolöschung](#kontolöschung).

## Mitgliedschaft

Geteilte Bereiche teilt ihr Besitzer über Einladungen, wer einen Link bekommt, tritt über ihn bei; Mitglieder können den Bereich verlassen, der Besitzer kann sie entfernen, das Teilen beenden oder einem Mitglied den Besitz anbieten ([#129](https://github.com/Murmli/MurmliV2/issues/129), [#143](https://github.com/Murmli/MurmliV2/issues/143)); Endpunkte, Link, Geheimnis und Vorgangs-ID stehen in [api.md](api.md#teilen).

`SyncMembership` (`Murmli.Backend.Sync/Membership`, scoped) führt die Vorgänge aus: Erzeugen und Widerrufen je in einer eigenen Transaktion unter der Sperre des Bereichs (`Sync:LockTimeout`), den Beitritt in einer eigenen unter der Sperre erst des persönlichen Bereichs des Kontos, dann des Bereichs ([Beitritt](#beitritt)), Entfernen eines Mitglieds, Verlassen und Beenden des Teilens je in einer eigenen unter der Sperre des Bereichs ([Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)), das Anbieten des Besitzes in einer eigenen unter der Sperre erst des persönlichen Bereichs des Besitzers, dann des Bereichs, das Annehmen eines Angebots in einer eigenen unter der Sperre erst des persönlichen Bereichs des Empfängers, dann des Bereichs, Zurückziehen und Ablehnen eines Angebots je in einer eigenen unter der Sperre des Bereichs ([Besitzwechsel](#besitzwechsel)), Auflisten und Vorschau ohne Sperre. Ablehnungen liefert es als Schlüssel aus `SyncMembershipRejection`:

| Vorgang | Prüfungen, in dieser Reihenfolge | Wirkung |
| --- | --- | --- |
| Einladung erzeugen (`CreateInvitationAsync`) | Den Bereich gibt es nicht, seine Art hat keinen registrierten Wurzel-Datentyp (so auch der persönliche Bereich) oder das Konto hat dort keinen aktiven Mitgliedseintrag: `scopeNotFound`; das Konto ist nicht Besitzer: `notScopeOwner`; der Bereich hat schon `Sync:Membership:MaxValidInvitationsPerScope` gültige Einladungen: `invitationLimitReached` | neue Zeile in `sync.invitations` mit dem SHA-256 des Geheimnisses, gültig für `Sync:Membership:InvitationLifetime` ab der Uhr des Servers; Log `SyncInvitationCreated` |
| Einladungen auflisten (`ListInvitationsAsync`) | `scopeNotFound` und `notScopeOwner` wie beim Erzeugen | die gültigen Einladungen nach ihrem Ablauf, dazu die Uhr des Servers |
| Einladung widerrufen (`RevokeInvitationAsync`) | `scopeNotFound` und `notScopeOwner` wie beim Erzeugen | setzt `ended_at`, wenn die Einladung zum Bereich gehört und noch nicht beendet ist, sonst nichts und ohne Ablehnung |
| Vorschau (`PreviewInvitationAsync`) | Eine Einladung mit dem SHA-256 des Geheimnisses gibt es nicht oder die Art ihres Bereichs hat keinen registrierten Wurzel-Datentyp: `invitationNotFound`; nur wenn das Konto dort keinen aktiven Mitgliedseintrag hat: die Einladung ist beendet (`invitationNotFound`) oder abgelaufen (`invitationExpired`) | Art des Bereichs, seine Bezeichnung über `ScopeLabel` des Wurzel-Datentyps, der Anzeigename des Besitzers und ob das Konto aktives Mitglied ist; schreibt nichts |
| Beitritt (`JoinAsync`) | siehe [Beitritt](#beitritt) | aktiver Mitgliedseintrag mit `role: "member"`; `SyncMembershipResult` mit Status, Grund und Bereich |
| Mitglied entfernen (`RemoveMemberAsync`) | `scopeNotFound` und `notScopeOwner` wie beim Erzeugen; der Eintrag gehört nicht zum Bereich, ist nicht aktiv oder ist der des Besitzers: `memberNotFound` | der Eintrag wird ehemalig ([Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)), alle offenen Einladungen des Bereichs enden |
| Verlassen (`LeaveAsync`) | `scopeNotFound` wie beim Erzeugen; das Konto ist Besitzer: `ownerCannotLeave` | der eigene Eintrag wird ehemalig, eine Zeile in `sync.departures`; Einladungen bleiben gültig |
| Teilen beenden (`EndSharingAsync`) | `scopeNotFound` und `notScopeOwner` wie beim Erzeugen | jeder aktive Eintrag außer dem des Besitzers wird ehemalig, alle offenen Einladungen des Bereichs enden, auch in einem Bereich ohne Mitglieder |
| Besitz anbieten (`OfferOwnershipAsync`) | siehe [Besitzwechsel](#besitzwechsel) | offenes Angebot am Eintrag des Mitglieds, ein offenes Angebot an ein anderes Mitglied endet |
| Angebot zurückziehen (`WithdrawOwnershipOfferAsync`) | `scopeNotFound` und `notScopeOwner` wie beim Erzeugen | das offene Angebot des Bereichs endet; ohne Angebot ändert sich nichts |
| Angebot annehmen (`AcceptOwnershipOfferAsync`) | siehe [Besitzwechsel](#besitzwechsel) | der Empfänger wird Besitzer, der bisherige Besitzer Mitglied, alle offenen Einladungen des Bereichs enden |
| Angebot ablehnen (`DeclineOwnershipOfferAsync`) | `scopeNotFound` wie beim Erzeugen | das Angebot am eigenen Eintrag endet; ohne Angebot ändert sich nichts |

- Gültig ist eine Einladung, die nicht beendet ist (`ended_at` leer) und deren `expires_at` nach der Uhr des Servers liegt. Beendet wird sie beim Widerrufen und, mit allen offenen Einladungen ihres Bereichs in derselben Transaktion, beim Entfernen eines Mitglieds, beim Beenden des Teilens und beim Annehmen eines Angebots des Besitzes; Verlassen beendet keine. Abgelaufene und beendete zählen nicht gegen die Grenze. Ihre Zeilen bleiben, bis der Ablauf `Sync:Membership:EndedInvitationRetention` (1 Tag) zurückliegt, auch bei beendeten; so lange antworten Vorschau und Beitritt einem aktiven Mitglied auch über eine beendete Einladung mit Erfolg. Danach entfernt das Aufräumen die Zeile ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)), und beide antworten jedem mit `invitationNotFound`, auch wo es vorher `invitationExpired` war.
- `sync.invitations` ist keine abgeglichene Tabelle: Geräte bekommen Einladungen nie über den Abgleich, und Änderungen daran erhöhen keine Version. Schreiben darf sie nur der Kern. Mit ihrem Bereich verschwinden Einladungen per `ON DELETE CASCADE` (Löschen des Wurzel-Datensatzes, Kontolöschung).
- Die ID einer neuen Einladung entsteht vor der Transaktion; nach einem unklaren Commit prüft die Execution Strategy, ob es die Zeile gibt, statt das Einfügen zu wiederholen.

| Einstellung | Standard | Erlaubt |
| --- | --- | --- |
| `Sync:Membership:InvitationLifetime` | `01:00:00` | `00:01:00` bis `7.00:00:00` |
| `Sync:Membership:MaxValidInvitationsPerScope` | 10 | 1 bis 1.000 |
| `Sync:Membership:EndedInvitationRetention` | `1.00:00:00` | `00:00:00` bis `30.00:00:00`; so lange nach ihrem Ablauf bleiben Einladungen gespeichert, auch beendete |
| `Sync:Membership:MaxForeignScopesPerAccount` | 42 | 1 bis 10.000; aktive Mitgliedschaften eines Kontos in fremden Bereichen über alle Arten, dazu offene Angebote des Besitzes in seinen eigenen Bereichen ([Besitzwechsel](#besitzwechsel)) |
| `Sync:DataTypes:<name>:MaxMembersPerScope` | aus `ScopeRoot`, bei Listen 42 | ab 2, nur für Wurzel-Datentypen; aktive Mitgliedseinträge je Bereich, der Besitzer zählt mit |

### Beitritt

1. Zuerst liest der Kern das gespeicherte Ergebnis zur Vorgangs-ID des Kontos ([api.md](api.md#teilen)): Ist es ein Beitritt, antwortet er damit, auch wenn die Einladung inzwischen beendet oder entfernt ist; ist es etwas anderes (etwa ein Kommando des Abgleichs mit derselben ID), mit `operationConflict`.
2. Er sucht die Einladung über den SHA-256 des Geheimnisses (fehlt sie: `invitationNotFound`) und legt wie `ChangeDisplayNameAsync` den persönlichen Bereich des Kontos an, falls er fehlt (das Konto ist weg oder markiert: `accountGone`).
3. Eine Transaktion (READ COMMITTED): Die erste Anweisung trägt die Vorgangs-ID in `sync.processed_commands` ein, mit der Art `join`, dem Bereich der Einladung als Bereich und Datensatz und leerem Datentyp (kein Datentyp hat einen leeren Namen). Steht die ID schon dort, antwortet er mit dem gespeicherten Ergebnis, wenn Art, Bereich und Datensatz übereinstimmen, sonst mit `operationConflict`. Danach sperrt er den persönlichen Bereich des Kontos und liest in einer eigenen Anweisung die Markierung „wird gelöscht“ (gesetzt oder kein persönlicher Bereich: `accountGone`), den Anzeigenamen und die Zahl seiner belegten Plätze fremder Bereiche (aktive Einträge ohne Rolle `owner` und offene Angebote des Besitzes in eigenen Bereichen, [Besitzwechsel](#besitzwechsel)); dann sperrt er den Bereich.
4. Unter beiden Sperren prüft er in dieser Reihenfolge: Den Bereich gibt es nicht mehr oder seine Art hat keinen registrierten Wurzel-Datentyp: `invitationNotFound`. Hat das Konto dort schon einen aktiven Eintrag (auch als Besitzer), ist der Beitritt angewendet, ohne etwas zu ändern, gleich ob die Einladung noch gilt. Sonst liest er die Einladung erneut: beendet oder entfernt `invitationNotFound`, abgelaufen `invitationExpired`; belegt das Konto schon `Sync:Membership:MaxForeignScopesPerAccount` Plätze fremder Bereiche, `membershipLimitReached`; hat der Bereich schon so viele aktive Einträge wie die Grenze seines Wurzel-Datentyps, `scopeFull`.
5. Sonst legt er den Mitgliedseintrag mit dem gelesenen Namen an (`role: "member"`, `state: "active"`); ein ehemaliger Eintrag des Kontos wird wieder aktiv und behält ID und Zeitpunkt des Anlegens. Eine Zeile des Kontos für den Bereich in `sync.departures` löscht er ([Entfernte Bereiche](#entfernte-bereiche)). Die Version des Bereichs steigt um eins. Die Einladung bleibt gültig, bis sie abläuft oder endet, und lässt weitere Konten beitreten.

- Das Ergebnis, auch eine Ablehnung, schreibt dieselbe Transaktion zur Vorgangs-ID (Status `applied` oder `rejected`, der Schlüssel als Grund). Nicht gespeichert sind `invitationNotFound` für einen unbekannten Hash, `accountGone` (die Transaktion rollt samt dem Eintrag der ID zurück) und `operationConflict`; eine Wiederholung prüft sie neu. Die Zeilen der Vorgangs-IDs entfernt das Aufräumen wie Kommando-IDs ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)).
- Findet der Kern nach einem Eintrag der ID, der nichts eingetragen hat, kein Ergebnis mehr, lässt er die Transaktion einmal neu laufen; scheitert der Eintrag an der gelöschten Zeile des Kontos (23503), ist das Ergebnis `accountGone`.
- Gleichzeitige Beitritte in einen Bereich warten auf dessen Sperre, gleichzeitige Beitritte eines Kontos auf die seines persönlichen Bereichs; so überschreiten sie die Grenzen nie gemeinsam.
- Die Geräte des neuen Mitglieds bekommen den Bereich mit vollständigem Stand, weil ihr Token ihn nicht kennt; die übrigen Mitglieder sehen im Delta nur den neuen Eintrag in `members`.
- Log `SyncInvitationUsed` für jedes Ergebnis eines Beitritts im Kern außer einer Wiederholung, bei der Vorschau nur für Ablehnungen des Kerns ([telemetry.md](telemetry.md#abgleich)), nicht für die Ablehnungen der API davor (Konto, Header, Rate-Limit, Body, unlesbares Geheimnis, [api.md](api.md#teilen)).

### Ende einer Mitgliedschaft

Entfernen eines Mitglieds, Verlassen und Beenden des Teilens laufen wie der Beitritt mit einer Vorgangs-ID ([api.md](api.md#teilen)), je in einer Transaktion (READ COMMITTED):

1. Die erste Anweisung trägt die Vorgangs-ID in `sync.processed_commands` ein, mit der Art `removeMember`, `leave` oder `endSharing`, dem Bereich, als Datensatz beim Entfernen der Mitglieds-ID, sonst dem Bereich, und leerem Datentyp. Steht die ID schon dort, antwortet er mit dem gespeicherten Ergebnis, wenn Art, Bereich und Datensatz übereinstimmen, sonst mit `operationConflict`, ohne etwas zu speichern. Solange die Zeile der Vorgangs-ID besteht, wirkt eine Wiederholung so nie ein zweites Mal, auch nicht, nachdem das entfernte Mitglied wieder beigetreten ist; die Zeilen entfernt das Aufräumen wie Kommando-IDs ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)), danach gilt eine Wiederholung als neuer Vorgang.
2. Danach sperrt er den Bereich und prüft in eigenen Anweisungen ([Mitgliedschaft](#mitgliedschaft)); eine Ablehnung speichert dieselbe Transaktion als `rejected` mit dem Schlüssel als Grund, ohne sonst etwas zu ändern.
3. Erst nach allen Prüfungen setzt er die betroffenen Einträge per `ExecuteUpdate` auf `state: "former"` (ein offenes Angebot des Besitzes an sie endet in derselben Anweisung, [Besitzwechsel](#besitzwechsel)) und löscht davon sofort jeden, auf den kein Datensatz des Bereichs verweist (`SyncMemberEntries`). Als Verweis zählt jedes Feld des Servers mit `MemberReference` jedes Datentyps der Art, auch eines, das nicht an Geräte geht, wie `createdBy` der Artikel: Wer je einen Artikel angelegt hat, bleibt allen Mitgliedern als ehemaliges Mitglied mit seinem letzten Namen sichtbar. Ein ehemaliger Eintrag behält ID, Namen und Rolle, spätere Änderungen des Anzeigenamens erreichen ihn nicht ([Bereiche und Mitglieder](#bereiche-und-mitglieder)).
4. Verlassen schreibt eine Zeile (Konto, Bereich) in `sync.departures`, Entfernen und Beenden des Teilens setzen `ended_at` an allen offenen Einladungen des Bereichs. Die Version des Bereichs steigt um eins, beim Beenden des Teilens nur, wenn es aktive Mitglieder gab.

- Die Geräte der Betroffenen sehen den Bereich danach nicht mehr und bekommen ihn mit der nächsten Antwort in `removedScopes`, nach dem Verlassen mit `removedByOwnAccount: true` ([Entfernte Bereiche](#entfernte-bereiche)); ihre späteren Kommandos in den Bereich sind `noAccess`. Die übrigen Mitglieder sehen im Delta nur den ehemaligen oder verschwundenen Eintrag in `members`.
- Fällt der letzte Verweis auf einen ehemaligen Eintrag später weg (der Datensatz wird gelöscht oder sein Verweis zeigt auf eine andere Person), entfernt der nächste Aufräum-Lauf den Eintrag und erhöht die Version des Bereichs ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)).
- Tritt ein ehemaliges Mitglied wieder bei, wird sein Eintrag mit derselben ID und dem aktuellen Namen wieder aktiv, und alte Verweise zeigen wieder auf ein Mitglied ([Beitritt](#beitritt)).
- `sync.departures` hat keinen Fremdschlüssel auf den Bereich: Die Zeile überlebt den Bereich, damit ein Verlassen auch nach dem Löschen durch den Besitzer als eigenes gilt. Sie verschwindet nur mit einem Beitritt des Kontos in den Bereich oder mit dem Konto (`ON DELETE CASCADE`), das Aufräumen lässt sie stehen.
- Nicht gespeichert sind `operationConflict` und `accountGone` (das Konto wird während des Vorgangs gelöscht, die Transaktion rollt samt dem Eintrag der ID zurück); eine Wiederholung prüft sie neu.
- Log `SyncMembershipOperationRejected` für jede Ablehnung im Kern außer der Antwort auf eine Wiederholung derselben Vorgangs-ID. Angewendete Vorgänge loggt der Kern nicht, die Logs ergeben keinen Verlauf der Mitgliedschaften ([telemetry.md](telemetry.md#abgleich)).

#### Betroffene Konten

Jede Einheit, die die Version eines Bereichs erhöht oder einen Bereich löscht, meldet in derselben Transaktion die Konten, die die Änderung betrifft ([#125](https://github.com/Murmli/MurmliV2/issues/125), `SyncLiveNotifications` in `Murmli.Backend.Sync/Live`): eine Anweisung `SELECT pg_notify(…)` auf dem Kanal `murmli_sync_live` vor ihrem letzten Schreiben ([database.md](database.md#abgleich)). Postgres stellt die Meldungen erst mit dem Commit zu: Eine zurückgerollte Einheit meldet nichts, auch kein verworfener Versuch der Execution Strategy oder ein zweiter Lauf nach einer Race; nach einem unklaren Commit kann eine Meldung doppelt kommen, was einem Anstoß nicht schadet. Abgelehnte, ignorierte, schon verarbeitete und gescheiterte Kommandos, Ablehnungen und Wiederholungen eines Vorgangs an der Mitgliedschaft und Einheiten, die nichts ändern, melden nichts. Die Konten liest die Einheit nach der Sperre ihres Bereichs mit einer eigenen Anweisung: im persönlichen Bereich der Besitzer (ohne Lesen), in einem geteilten die Konten der aktiven Mitgliedseinträge.

| Einheit | Gemeldete Konten | Absender |
| --- | --- | --- |
| Kommando eines Geräts (`/v1/sync`), das einen Datensatz anlegt, ändert oder löscht | die Konten, die den Bereich sehen | Konto und Gerät der Anfrage |
| Anlegen eines Wurzel-Datensatzes | das Konto, das ihn anlegt (einziges Mitglied des neuen Bereichs) | wie beim Kommando |
| Löschen eines Wurzel-Datensatzes | die aktiven Mitglieder, gelesen vor dem Löschen des Bereichs | wie beim Kommando |
| Server als Schreiber (`SyncServerWriter`, auch `CheckedItemsCleanupContributor`) | wie beim Kommando eines Geräts | bei `OnBehalfOf` das Konto ohne Gerät, bei `System` keiner |
| Erster Abgleich eines Kontos (Kommandos der Beiträge) und Schreiben des Profils (`accountProfile`) | wie beim Server als Schreiber, also das Konto selbst | wie beim Server als Schreiber |
| Beitritt | die aktiven Mitglieder nach der Änderung samt dem neuen | das handelnde Konto ohne Gerät |
| Mitglied entfernen, Verlassen, Teilen beenden | die aktiven Mitglieder nach der Änderung und die entfernten, gelesen vor dem Ende ihrer Einträge | das handelnde Konto ohne Gerät |
| Besitz anbieten, Angebot zurückziehen, annehmen, ablehnen | die aktiven Mitglieder nach der Änderung | das handelnde Konto ohne Gerät |
| Übernahme des Anzeigenamens in einen Bereich, auch in Schritt 7 des Aufräumens | die aktiven Mitglieder des Bereichs | keiner |
| Markierung „wird gelöscht“ (Punkt 1 der [Kontolöschung](#kontolöschung)) | `gone` für das Konto | – |
| Löschen eines eigenen Bereichs bei der Kontolöschung (Punkt 2) | die aktiven Mitglieder samt dem Konto, gelesen unter der Sperre des Bereichs vor dem Löschen | keiner |
| Beenden einer fremden Mitgliedschaft bei der Kontolöschung (Punkt 3) | die übrigen aktiven Mitglieder und das Konto selbst, damit seine Geräte noch einmal abgleichen und 410 bekommen | keiner |
| Entfernen ehemaliger Mitgliedseinträge (Schritt 5 des Aufräumens) | die aktiven Mitglieder des Bereichs | keiner |

- Keine Meldung bekommen das Entfernen abgelaufener Löschmarkierungen (keine neue Version, die Daten bleiben gleich; ein Gerät unter der neuen Untergrenze bekommt den vollständigen Stand mit seinem nächsten regelmäßigen Abruf), das Entfernen von Kommando-IDs und von Einladungen (Geräte sehen beides nicht) und Erzeugen und Widerrufen einer Einladung.
- Vorgänge an der Mitgliedschaft kennen kein Gerät (`Murmli-Device-Id` gibt es dort nicht): Ihre Meldungen nennen als Absender nur das Konto, das Gerät steht als `-`.
- Beim ersten Abgleich eines Kontos laufen mehrere Kommandos in einer Transaktion und melden dasselbe Konto mehrmals; gleiche Meldungen einer Transaktion stellt Postgres nur einmal zu.
- Format, Text mit einem Leerzeichen zwischen den Teilen und IDs im Format `N` (32 Hexadezimalziffern): `nudge <Konto des Absenders oder -> <Gerät des Absenders oder -> <Konto> <Konto> …` mit höchstens 200 Konten je Meldung, und `gone <Konto>`; die Selbstprüfung des Mithörens sendet `probe <Instanz> <Prüfung>` ([Mithören](#mithören)). Mehr Konten verteilt dieselbe Anweisung auf mehrere Meldungen, denn `Sync:DataTypes:<name>:MaxMembersPerScope` hat keine Obergrenze und Postgres nimmt nur Meldungen unter 8000 Bytes; 200 Konten sind etwa 6,7 KB.
- Die Meldungen tragen nur Konto-IDs und die Geräte-ID, nie Inhalte, und eigener Code loggt sie nie; mit `Telemetry:RecordSensitiveData` stehen sie samt Konto-IDs als Parameter von `pg_notify` in den EF-Core-Command-Logs ([telemetry.md](telemetry.md#sensible-daten)).
- Tests hören den Kanal mit `LiveNotificationRecorder` (`Murmli.Backend.Api.Tests/Infrastructure`) auf einer eigenen Verbindung ohne Pool mit; der Kanal gilt je Datenbank, so sehen Tests mit eigener Datenbank nur ihre eigenen Meldungen und die Selbstprüfung der `ApiHost` auf dieser Datenbank, deren `probe`-Meldungen der Recorder überspringt ([Mithören](#mithören)).

Jede Instanz der API hört die Meldungen mit, stößt die Geräte der gemeldeten Konten über den [Live-Kanal](#live-kanal) an und beendet bei `gone` die Verbindungen des Kontos ([Mithören](#mithören)).

### Besitzwechsel

Der Besitzer eines geteilten Bereichs bietet einem aktiven Mitglied mit `role: "member"` den Besitz an ([#143](https://github.com/Murmli/MurmliV2/issues/143)). Je Bereich gibt es höchstens ein offenes Angebot, es läuft nicht ab und ändert weder Rollen noch Rechte, bis der Empfänger es annimmt: Dann wird er Besitzer und der bisherige Besitzer Mitglied.

Anbieten, Zurückziehen, Annehmen und Ablehnen laufen wie das Ende einer Mitgliedschaft mit einer Vorgangs-ID, je in einer Transaktion (READ COMMITTED), mit den Arten `offerOwnership` (als Datensatz die Mitglieds-ID des Empfängers), `withdrawOwnershipOffer`, `acceptOwnershipOffer` und `declineOwnershipOffer` (als Datensatz der Bereich); Wiederholungen, nicht gespeicherte Ergebnisse und Logs gelten wie dort ([Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)).

1. Anbieten sperrt erst den persönlichen Bereich des Besitzers, dann den Bereich, und prüft in eigenen Anweisungen in dieser Reihenfolge: `scopeNotFound` und `notScopeOwner` wie beim Erzeugen einer Einladung ([Mitgliedschaft](#mitgliedschaft)); der Eintrag gehört nicht zum Bereich, ist nicht aktiv oder hat nicht die Rolle `member` (so auch der des Besitzers): `memberNotFound`; hält das Mitglied das Angebot schon, ist der Vorgang angewendet, ohne etwas zu ändern; hat der Bereich noch kein offenes Angebot und belegt der Besitzer schon `Sync:Membership:MaxForeignScopesPerAccount` Plätze fremder Bereiche: `membershipLimitReached`.
2. Sonst beendet eine Anweisung ein offenes Angebot an ein anderes Mitglied, erst eine zweite setzt `ownership_offered_at` am Eintrag des Empfängers, weil Postgres den eindeutigen Index auf offene Angebote sofort je Zeile prüft, nicht erst am Ende der Anweisung. Die Version des Bereichs steigt um eins.
3. Zurückziehen (Besitzer; `scopeNotFound` und `notScopeOwner` wie oben) und Ablehnen (Empfänger; ohne aktiven Eintrag im Bereich `scopeNotFound`) sperren nur den Bereich und beenden das Angebot. Die Version steigt nur, wenn es eines gab; ohne Angebot ist der Vorgang angewendet, ohne etwas zu ändern.
4. Annehmen liest nach dem Eintrag der Vorgangs-ID ohne Sperre die Art des Bereichs, die sich nie ändert (fehlt der Bereich oder hat seine Art keinen registrierten Wurzel-Datentyp: `scopeNotFound`). Dann sperrt es wie das Anlegen eines Wurzel-Datensatzes den persönlichen Bereich des Empfängers, liest in einer eigenen Anweisung dessen Markierung „wird gelöscht“ (gesetzt: `accountGone`) und die Zahl seiner eigenen Bereiche der Art. Ohne persönlichen Bereich ist das Konto nirgends Mitglied (Beitritt und Anlegen eines Wurzel-Datensatzes legen ihn vorher an): `scopeNotFound`, so erfährt auch ein solches Konto nicht, ob es den Bereich gibt. Sonst sperrt es erst dann den Bereich. Unter beiden Sperren prüft es in dieser Reihenfolge: Den Bereich gibt es nicht mehr oder der Empfänger hat dort keinen aktiven Eintrag: `scopeNotFound`; sein Eintrag hält kein Angebot: `ownershipOfferNotFound`; die Löschung des Kontos des Besitzers hat begonnen: `scopeNotFound`, der Bereich geht mit diesem Konto ([Kontolöschung](#kontolöschung)); der Empfänger besitzt schon so viele Bereiche der Art, wie die Grenze eigener Bereiche ihres Wurzel-Datentyps erlaubt: `ownedScopeLimitReached`, das Angebot bleibt offen.
5. Sonst setzt eine Anweisung den Eintrag des bisherigen Besitzers auf `role: "member"`, erst eine zweite den des Empfängers auf `role: "owner"` und beendet dabei sein Angebot, weil Postgres den eindeutigen Index auf den Eintrag des Besitzers sofort je Zeile prüft, nicht erst am Ende der Anweisung. Der Bereich bekommt den Empfänger als Besitzer (`owner_account_id`), alle offenen Einladungen des Bereichs enden, und die Version steigt um eins.

- Ein offenes Angebot belegt beim Besitzer einen Platz der Grenze fremder Bereiche ([Grenzen](#grenzen)): Wird er mit der Annahme Mitglied, tritt seine Mitgliedschaft an die Stelle des Angebots, die Summe bleibt gleich, und auch wiederholte Wechsel heben ihn nie über die Grenze. Ein Besitzer an der Grenze kann deshalb keinen Besitz anbieten und tritt mit einem offenen Angebot an der Grenze keinem weiteren Bereich bei (`membershipLimitReached`). Ein Angebot an ein anderes Mitglied ersetzt das offene und belegt keinen weiteren Platz. Anbieten und Beitritt eines Kontos warten auf die Sperre seines persönlichen Bereichs, so überschreiten sie die Grenze nie gemeinsam.
- Die eigenen Bereiche des Empfängers zählt das Annehmen wie das Anlegen eines Wurzel-Datensatzes unter der Sperre seines persönlichen Bereichs, so überschreiten gleichzeitiges Annehmen und Anlegen die Grenze eigener Bereiche nie gemeinsam ([Grenzen](#grenzen)).
- Ab dem Wechsel hat der bisherige Besitzer die Rechte eines Mitglieds: Das Löschen des Wurzel-Datensatzes von einem seiner Geräte, auch eines, das schon vor dem Wechsel wartete, ist `noAccess`, und der Bereich bleibt für alle bestehen. Einladen, Mitglieder entfernen, das Teilen beenden und den Besitz anbieten kann nur noch der neue Besitzer. Die Geräte aller Mitglieder sehen die neuen Rollen mit dem nächsten Abgleich in `members`.
- Endet die Mitgliedschaft des Empfängers (Verlassen, Entfernen, Teilen beenden), endet das Angebot in derselben Anweisung ([Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)); ein ehemaliger Eintrag trägt nie ein Angebot.
- Geräte erfahren ein Angebot nur über `ownershipOffered` in `members` ([Bereiche und Mitglieder](#bereiche-und-mitglieder)), `true` nur für Besitzer und Empfänger. Jede Änderung eines Angebots erhöht die Version des Bereichs, so sehen beide sie mit dem nächsten Abgleich.

## Live-Kanal

Über den Live-Kanal stößt der Server Geräte zum Abgleich an, damit Änderungen anderer Geräte und Mitglieder ohne Warten auf den regelmäßigen Abruf ankommen ([#125](https://github.com/Murmli/MurmliV2/issues/125)). Er trägt nur Anstöße, nie Daten: Was sich geändert hat, holt das Gerät mit einer normalen Runde über `POST /v1/sync`. Die Anstöße kommen aus den Meldungen an die betroffenen Konten, die jede Instanz mithört ([Mithören](#mithören)).

### Endpunkt und Ereignisse

`GET /v1/sync/live` mit Anmeldung und dem Header `Murmli-Device-Id` (wie bei `/v1/sync`, [Kennungen](#kennungen)) antwortet mit 200 und einem Strom von Server-Sent Events (`text/event-stream`), ohne Caching (`Cache-Control: no-cache,no-store`, `Pragma: no-cache`) und ohne Kompression (`Content-Encoding: identity`). Jeder Rahmen geht sofort über die Leitung. Prüfungen vor dem Strom und ihre Antworten stehen in [api.md](api.md#live-kanal).

| Rahmen | Wann |
| --- | --- |
| `event: connected` mit leerer Zeile `data:` | als Erstes, sobald die Verbindung steht |
| `event: changed` mit leerer Zeile `data:` | wenn eine festgeschriebene Änderung das Konto betrifft und nicht von diesem Gerät kommt, außerdem einmal nach jedem Wiederverbinden des Mithörens ([Mithören](#mithören)); das Gerät startet daraufhin eine Runde. Nach jedem `changed` wartet der Strom `Sync:Live:NudgeCoalescingWindow` (Standard 500 ms), Anstöße in dieser Zeit fasst er zu einem `changed` danach zusammen |
| Kommentar `: heartbeat` | alle `liveHeartbeatSeconds` Sekunden (Standard 25), solange sonst nichts kommt; hält Zwischenstationen offen, das Gerät erkennt daran eine tote Verbindung |
| `event: closing` mit `data: {"reconnectWindowSeconds":n}` | als Letztes, wenn der Server die Verbindung beendet; danach schließt er den Strom |

`reconnectWindowSeconds` ist das Zeitfenster in Sekunden, über das das Gerät sein Wiederverbinden zufällig streut:

| Ende | `reconnectWindowSeconds` |
| --- | --- |
| Höchstdauer erreicht | 0 |
| Dasselbe Gerät hat eine neue Verbindung geöffnet (ersetzt) | 0 |
| Die Instanz fährt herunter | `Sync:Live:ShutdownReconnectWindowSeconds` (Standard 60) |
| Die Löschung des Kontos hat begonnen (Meldung `gone`, [Mithören](#mithören)); das Gerät bekommt beim Wiederverbinden 410 `account-gone` | 0 |

Der Strom trägt keine IDs und keine Inhalte, die Rahmen haben kein Feld `id`, und der Server wertet `Last-Event-ID` nicht aus: Ein verpasster Anstoß geht nicht verloren, weil die Runde nach dem nächsten `connected` alles holt. Bricht das Gerät die Verbindung ab, endet sie auf dem Server still, ohne Log.

### Verhalten der App

Entschieden, noch nicht gebaut: die Live-Verbindung der App ([#127](https://github.com/Murmli/MurmliV2/issues/127)). Sie hält sich an diesen Vertrag:

1. Nach `connected` startet sie eine Runde, denn zwischen zwei Verbindungen kann sie Anstöße verpasst haben.
2. Nach `closing` wartet sie eine zufällige Zeit innerhalb von `reconnectWindowSeconds` und verbindet sich neu (bei 0 sofort).
3. Endet der Strom ohne `closing` (Netz, Abbruch, ausbleibende Lebenszeichen), wartet sie eine zufällige Zeit innerhalb von `liveReconnectWindowSeconds` aus den [Vorgaben](#vorgaben) und verbindet sich neu.
4. Antwortet der Server statt mit dem Strom mit einem Fehler, gilt Punkt 3 nicht: Bei 429 `rate-limited` oder 503 `service-unavailable` wartet sie genau `Retry-After` (wie bei `/v1/sync`, [Fehler der ganzen Anfrage](#fehler-der-ganzen-anfrage)), bei 401 erneuert sie das Token wie bei jedem Endpunkt, bei 410 `account-gone` verbindet sie sich nicht neu und startet eine Runde, deren `accountGone` das Konto auf dem Gerät beendet. Scheitert der Verbindungsaufbau sonst (kein Netz, Zeitüberschreitung, 400, andere Statuscodes), wartet sie wie nach einer gescheiterten Runde eine zufällige Zeit bis zum nächsten Abstand der Folge 1, 2, 5, 10, 30, 60 s ([Steuerung der Runden](#steuerung-der-runden)); erst ein `connected` setzt die Folge zurück.

Entfällt, sobald die App den Kanal nutzt und ihr Abschnitt hier steht.

### Verbindungen einer Instanz

`LiveConnectionRegistry` hält die offenen Verbindungen jeder Instanz der API im Speicher, nach dem Konto, das der Server zum Token gefunden hat; Geräte-IDs vergleicht sie nur innerhalb der Verbindungen eines Kontos.

- Je Konto und Gerät gibt es höchstens eine Verbindung: Eine neue Verbindung desselben Geräts ersetzt die alte, die mit `closing` und Fenster 0 endet.
- Je Konto höchstens `Sync:Live:MaxConnectionsPerAccount` Verbindungen (Standard 3, in Dev und lokal 10). Ist die Zahl erreicht, weist der Server ein weiteres Gerät mit 429 `rate-limited` und `Retry-After` aus `Sync:Live:ConnectionLimitRetryAfter` (Standard 5 Minuten) ab und lässt die bestehenden Verbindungen offen.
- Unter einer Sperre zählt, ersetzt und entfernt die Registry nur; das Ende einer ersetzten Verbindung signalisiert sie erst nach der Sperre, über eine `TaskCompletionSource` mit asynchronen Fortsetzungen, damit der Strom der alten Verbindung nie auf dem Thread der neuen weiterläuft. Eine Verbindung entfernt nur sich selbst, nie eine neuere desselben Geräts.
- Je Verbindung wartet höchstens ein Anstoß. Ein weiterer, solange einer wartet, geht in ihm auf: als `dropped` gezählt, wenn der Strom gerade schreibt (ein Hinweis auf eine langsame Verbindung), sonst als `coalesced`. Verloren geht dabei nichts, denn die Runde nach dem wartenden Anstoß holt alles. Anstoßen und Beenden aller Verbindungen eines Kontos (`Nudge`, `EndAccount`) wählen die Verbindungen unter der Sperre und signalisieren erst danach.
- Die Zähler gelten je Instanz; mit zwei Instanzen kann ein Konto bis zum Doppelten offen halten.

### Dauer und Herunterfahren

- Das Token prüft der Server nur beim Verbinden. Jede Verbindung endet deshalb spätestens nach `Sync:Live:MaxDuration` (Standard 20 Minuten) plus einem zufälligen Anteil von `Sync:Live:MaxDurationSpread` (Standard 5 Minuten), mit `closing` und Fenster 0; das Gerät verbindet sich mit einem frischen Token neu ([authentication.md](authentication.md#anmeldung)). Die Summe beider Werte darf 29 Minuten nicht übersteigen.
- Fährt eine Instanz herunter (`IHostApplicationLifetime.ApplicationStopping`), sendet jede ihrer Verbindungen `closing` mit `Sync:Live:ShutdownReconnectWindowSeconds` und endet, so verteilen sich die Geräte beim Wiederverbinden über das Fenster. Laufende Anfragen an `/v1/sync` beendet die Instanz noch: Die Frist `Sync:RequestDeadline` (45 s) muss kürzer sein als die Zeitgrenze des Herunterfahrens der API (60 s), sonst startet sie nicht. Zeitlicher Ablauf: [azure.md](azure.md#herunterfahren).
- Lebenszeichen, Höchstdauer, Streuung, Fenster und das Zusammenfassen der Anstöße laufen in Echtzeit, nie über den `TimeProvider`.

### Mithören

Jede Instanz der API hört die Meldungen an die betroffenen Konten ([Betroffene Konten](#betroffene-konten)) mit dem Hintergrunddienst `LiveListener` mit und stößt darüber ihre eigenen Verbindungen an; mit zwei Instanzen hört jede mit.

- Verbindung: `LiveListener` klont die Verbindung von EF Core per `CloneWithAsync` mit `Pooling=false` und `Application Name` `murmli-live-listener`, bei jedem Wiederverbinden neu, und sendet darauf `LISTEN murmli_sync_live` (`SyncLiveNotifications.ListenAsync`). Der Klon meldet sich an wie jeder andere Zugriff, in Azure mit einem frischen Entra-Token ([database.md](database.md#verbindungspool)); er gehört nicht zum Pool, weil `LISTEN` für die Sitzung gilt und die Verbindung dauerhaft belegt. Nie über einen Pooler im Transaktionsmodus, er verlöre die Sitzung samt `LISTEN`. Öffnen, `LISTEN` und die Selbstprüfung laufen ohne Spans (`SuppressInstrumentationScope`), sonst entstünde ohne Anfrage alle 30 Sekunden ein Trace.
- Anstoßen: `nudge` stößt auf dieser Instanz alle Verbindungen der gemeldeten Konten an, außer der des Absenders (dasselbe Konto und dasselbe Gerät); ohne Gerät des Absenders, etwa nach Vorgängen an der Mitgliedschaft, alle Geräte der Konten. `gone` beendet alle Verbindungen des Kontos mit `closing` und Fenster 0 (Grund `account_deleted`) und merkt sich das Konto für `Sync:Live:MaxDuration` plus `Sync:Live:MaxDurationSpread`: Eine Verbindung, die ihr Konto vor der Markierung las und sich erst nach `gone` anmeldet, bekommt 410 `account-gone` (Grund `account_gone`). Unlesbare Meldungen (`SyncLiveNotifications.TryParse`) übergeht die Instanz still.
- Selbstprüfung: Alle `Sync:Live:SelfCheckInterval` (Standard 30 s) sendet die Instanz auf der Verbindung des Mithörens `probe <Instanz> <Prüfung>` (`SyncLiveNotifications.SendProbeAsync`) und wartet auf ihre eigene Meldung; Prüfungen anderer Instanzen übergeht sie. Senden und Warten zusammen enden nach `Sync:Live:SelfCheckTimeout` (Standard 10 s), danach braucht Npgsql für die Abbruchanfrage an Postgres höchstens etwa die Verbindungs-Zeitgrenze. Die Meldung belegt Verbindung, Anmeldung am Kanal und Zustellung zugleich. Bleibt sie aus, gilt die Verbindung als verloren.
- Verlust: Bricht die Verbindung ab, scheitern Öffnen oder `LISTEN` oder bleibt die Selbstprüfung aus, verbindet die Instanz sofort neu, nach weiteren Fehlschlägen nach 1 s, danach jeweils doppelt so lange, höchstens 30 s; ein erfolgreiches `LISTEN` setzt die Folge zurück. Keine Exception beendet den Dienst und damit die API.
- Meldungen ohne Zuhörer hebt Postgres nicht auf, während eines Ausfalls gehen sie verloren. Nach jedem erfolgreichen `LISTEN` stößt die Instanz deshalb jede ihrer Verbindungen einmal an, in zufälliger Reihenfolge gleichmäßig über `Sync:Live:UnannouncedReconnectWindowSeconds` verteilt, damit die Runden der Geräte nicht gleichzeitig ankommen. Ein Konto, dessen `gone` in den Ausfall fiel, behält seine Verbindungen bis zur Höchstdauer, seine Geräte bekommen mit der Runde nach dem Anstoß aber 410 `account-gone`.
- Selbstprüfung, Wartezeiten und das Merken der Konten aus `gone` laufen in Echtzeit, nie über den `TimeProvider`. Telemetrie: [telemetry.md](telemetry.md#live-kanal).

### Einstellungen

| Schlüssel | Standard | Erlaubt |
| --- | --- | --- |
| `Sync:Live:HeartbeatSeconds` | 25 | 1 bis 120 |
| `Sync:Live:MaxDuration` | 00:20:00 | 100 ms bis 29 Minuten |
| `Sync:Live:MaxDurationSpread` | 00:05:00 | 0 bis 29 Minuten, mit `MaxDuration` zusammen höchstens 29 Minuten |
| `Sync:Live:ShutdownReconnectWindowSeconds` | 60 | 0 bis 3.600 |
| `Sync:Live:UnannouncedReconnectWindowSeconds` | 5 | 1 bis 3.600 |
| `Sync:Live:MaxConnectionsPerAccount` | 3 | 1 bis 1.000 |
| `Sync:Live:ConnectionLimitRetryAfter` | 00:05:00 | 1 Sekunde bis 1 Stunde |
| `Sync:Live:SelfCheckInterval` | 00:00:30 | 100 ms bis 10 Minuten |
| `Sync:Live:SelfCheckTimeout` | 00:00:10 | 100 ms bis 1 Minute, höchstens `SelfCheckInterval` |
| `Sync:Live:NudgeCoalescingWindow` | 00:00:00.500 | 0 bis 10 Sekunden |
| `Sync:RateLimits:LiveConnectsPerDevicePerMinute` | 10 | 1 bis 1.000.000 |

`Sync:Live:MaxConnectionsPerAccount` und `Sync:Live:ShutdownReconnectWindowSeconds` reicht der AppHost je Umgebung als `Sync__Live__…` an `api`, nur wenn sie gesetzt sind (`WithLiveSettings` in `Api/Extensions.cs`, Werte nur in `appsettings.azure-<name>.json` und `appsettings.Development.json`); sonst gilt der Standard.

## Grenzen

| Grenze | Wert | Antwort |
| --- | --- | --- |
| Größe des Bodys | 1.000.000 Byte (UTF-8) | 413, nichts verarbeitet |
| Kommandos je Anfrage | 500 | 413, nichts verarbeitet |
| Feldwerte und Längen | je Datentyp, etwa Name eines Artikels 1 bis 256 UTF-16-Einheiten | nur dieses Kommando `rejected` mit `invalid`, die übrigen laufen weiter |
| Datensätze je Bereich | je Datentyp, Artikel je Liste 1.000 | `rejected` mit `limitExceeded` |
| Eigene Bereiche je Konto | je Wurzel-Datentyp, eigene Listen 42 | `rejected` mit `limitExceeded`, auch bei gleichzeitigen Anfragen genau; beim Annehmen eines Angebots des Besitzes 409 `owned-scope-limit-reached` ([Besitzwechsel](#besitzwechsel)) |
| Anfragen je Gerät | 120 je Minute | 429 |
| Anfragen je Konto | 600 je Minute | 429 |
| Kommandos je Konto | bis zu 2.000 auf einmal, danach 33 je Minute nachgefüllt (im Mittel rund 2.000 je Stunde); nach einer Pause höchstens rund 4.000 innerhalb einer Stunde | 429 |
| Löschungen in einem Delta | Schwelle: Summe der Höchstzahlen an Datensätzen je Bereich über die Datentypen der Art ohne Einzel-Datentypen (ihr Datensatz wird nie gelöscht), bei Listen 1.001 | vollständiger Stand statt Löschungen |
| Zeit für Kommandos | 20 s je Anfrage, das erste Kommando läuft immer | Ergebnisse nur für die vorderen Kommandos |
| Änderungen des Anzeigenamens | 5 je Konto und UTC-Tag der Serveruhr, das Bestätigen des unveränderten Namens zählt nicht | 409 `display-name-change-limit-reached` mit `nextChangeAt`, kein Rate-Limit ([api.md](api.md#anzeigename)) |
| Gültige Einladungen je Bereich | 10, abgelaufene und beendete zählen nicht | 409 `invitation-limit-reached` ([Mitgliedschaft](#mitgliedschaft)) |
| Personen je geteiltem Bereich | je Wurzel-Datentyp, bei Listen 42; nur aktive Einträge, der Besitzer zählt mit | 409 `scope-full` beim Beitritt, auch bei gleichzeitigen Beitritten genau ([Beitritt](#beitritt)) |
| Fremde Bereiche je Konto | 42 über alle Arten, eigene zählen nicht, ein offenes Angebot des Besitzes in einem eigenen Bereich belegt einen Platz | 409 `membership-limit-reached` beim Beitritt und beim Anbieten des Besitzes, auch bei gleichzeitigen Vorgängen eines Kontos genau ([Besitzwechsel](#besitzwechsel)) |
| Einladungen erzeugen | 20 je Konto und Stunde | 429 ([api.md](api.md#teilen)) |
| Vorschau und Beitritt | zusammen 30 je Konto und Minute | 429 ([api.md](api.md#teilen)) |
| Übrige Vorgänge des Teilens | 60 je Konto und Minute | 429 ([api.md](api.md#teilen)) |
| Live-Verbindungen je Konto | 3 gleichzeitig, je Instanz; eine neue Verbindung desselben Geräts ersetzt die alte | 429 `rate-limited` mit `Retry-After` 5 Minuten, die bestehenden bleiben ([Live-Kanal](#verbindungen-einer-instanz)) |
| Verbindungsaufbau des Live-Kanals je Gerät | 10 je Minute, je Konto und Gerät | 429 |

- Die Werte sind Standards im Code, Umgebungen können sie überschreiben (`Sync:MaxRequestBytes`, `Sync:MaxCommandsPerRequest`, `Sync:CommandPhaseBudget`, `Sync:RateLimits:DeviceRequestsPerMinute`, `Sync:RateLimits:AccountRequestsPerMinute`, `Sync:RateLimits:AccountCommandsPerHour`, `Sync:DataTypes:<name>:MaxRecordsPerScope`, `Sync:DataTypes:<name>:MaxOwnedScopesPerAccount`, `Sync:MaxDisplayNameChangesPerDay` von 1 bis 1.000, `Sync:Membership:MaxValidInvitationsPerScope`, `Sync:Membership:MaxForeignScopesPerAccount`, `Sync:DataTypes:<name>:MaxMembersPerScope`, `Sharing:RateLimits:InvitationsPerHour`, `Sharing:RateLimits:InvitationUsesPerMinute`, `Sharing:RateLimits:OperationsPerMinute`, `Sync:Live:MaxConnectionsPerAccount`, `Sync:Live:ConnectionLimitRetryAfter`, `Sync:RateLimits:LiveConnectsPerDevicePerMinute`); Längen von Feldern stehen nur im Code. Die App prüft dieselben Grenzen der Datentypen vor dem Einreihen, so entsteht kein Kommando, das der Server nie annimmt ([Schreiben](#schreiben)).
- Die Grenze je Gerät gilt je Konto und Gerät, eine geratene Geräte-ID bremst kein anderes Konto. Erneut gesendete, schon verarbeitete Kommandos zählen mit. Die Zähler gelten je Instanz der API.
- Anfragen je Gerät und je Konto zählen in festen Fenstern von einer Minute; `Retry-After` nennt die Zeit bis zum Ende des laufenden Fensters. Kommandos je Konto fasst ein Eimer mit `Sync:RateLimits:AccountCommandsPerHour` Plätzen, den der Server laufend um ein Sechzigstel davon je Minute auffüllt, abgerundet und mindestens um eins; `Retry-After` nennt die ganzen Minuten, bis genug nachgefüllt ist.
- Ein Gerät, das genau `Retry-After` wartet, kann noch einmal 429 bekommen, bei jeder der drei Grenzen: Bei Anfragen je Gerät und je Konto wechselt das Fenster nur in Schritten von 100 ms, oder statt der einen der beiden Grenzen greift nun die andere; bei Kommandos je Konto kann `Retry-After` bis zu einer Minute zu kurz sein, die nächste 429 nennt dann eine Minute. Das Gerät behandelt jede weitere 429 wie die erste und verliert nichts.
- Was gezählt ist, gibt der Server nicht zurück, und die Grenze, die eine Anfrage abweist, zählt sie nicht. Hat das Konto seine Anfragen im laufenden Fenster schon verbraucht, weist der Server die Anfrage ab, bevor sie bei einer der beiden Grenzen zählt. Sonst zählt sie bei Anfragen je Gerät, sobald sie diese Grenze passiert, auch wenn sie danach an der Grenze je Konto scheitert; bei Anfragen je Konto, sobald sie auch diese passiert, auch wenn sie danach mit 413, 400, 429, 410 oder 503 endet. Eine an der Grenze je Gerät abgewiesene Anfrage zählt beim Konto nicht, so verbraucht ein Gerät in einer Schleife nicht die Anfragen der übrigen Geräte des Kontos. Kommandos je Konto zählt der Server erst nach der Prüfung ihrer Zahl und nur bei Anfragen mit Kommandos: Eine dort abgewiesene Anfrage verbraucht keine Kommandos, und eine Anfrage ohne Kommandos geht auch dann durch, wenn keine Kommandos mehr frei sind.
- `Sync:RateLimits:AccountCommandsPerHour` muss mindestens `Sync:MaxCommandsPerRequest` sein, sonst startet die API nicht: Eine Anfrage mit der größten erlaubten Zahl an Kommandos käme sonst nie durch.

## Aufbewahrung und Aufräumen

Löschmarkierungen und Kommando-IDs bleiben 45 Tage (`Sync:Retention`); dieselbe Dauer gilt für die Ablehnung zu alter Kommandos als `tooOld` ([Zeit](#zeit)). Danach entfernt sie das Aufräumen ([#132](https://github.com/Murmli/MurmliV2/issues/132)). Die Dauer ist nur eine Kostenfrage: Ein Gerät, dessen Token unter der Untergrenze eines Bereichs liegt, lädt den Bereich einmal vollständig und verliert nichts ([Vollständiger Stand und Änderungen](#vollständiger-stand-und-änderungen)).

Den Lauf startet der Hintergrunddienst `SyncCleanupService` der API eine Minute nach ihrem Start (`Sync:Cleanup:InitialDelay`) und danach alle 24 Stunden (`Sync:Cleanup:Interval`), solange die Instanz läuft; `Sync:Cleanup:Enabled=false` schaltet ihn ab. Die Richtigkeit hängt nicht am Zeitplan, ein ausgefallener Lauf verschiebt nur Kosten. Betrieb in Azure: [azure.md](azure.md#aufräumen-des-abgleichs). Ein Lauf (`SyncCleanupRunner.RunAsync`) geht so vor:

1. Lease: Eine Anweisung trägt den Lauf in die einzige Zeile von `sync.cleanup_lease` ein, wenn sie frei oder abgelaufen ist, für `Sync:Cleanup:LeaseDuration` (10 Minuten). Sonst endet der Lauf ohne Arbeit mit `SyncCleanupSkipped`. So läuft über alle Instanzen, Revisionen und Aufrufe auf Abruf höchstens ein Lauf. Der Lauf nimmt die Lease einmal und verlängert sie nie, bricht eine Minute vor ihrem Ende ab und gibt sie am Ende frei, auch nach einem Fehler oder Abbruch.
2. Löschmarkierungen, je Bereich in einer eigenen Transaktion: Die Untergrenze des Bereichs steigt auf die höchste Version unter seinen bis zu 1.000 (`Sync:Cleanup:BatchSize`) abgelaufenen Löschmarkierungen mit den kleinsten Versionen, danach löscht dieselbe Transaktion die abgelaufenen Löschmarkierungen bis zu dieser Version. Bricht der Lauf ab, gilt beides oder keins. Jüngere Löschmarkierungen bleiben, auch wenn ihre Version nach einem Sprung der Uhr unter der Untergrenze liegt. Hat ein Bereich mehr abgelaufene Löschmarkierungen, kommt er in der nächsten Runde wieder dran. Bekommt eine Transaktion die Sperre ihres Bereichs nicht (`Sync:LockTimeout`, auch nach den Wiederholungen), bleibt der Bereich bis zum nächsten Lauf liegen.
3. Kommando-IDs in Portionen zu 1.000, jede in einer eigenen Transaktion, bis eine Portion leer bleibt. Entfernt wird eine ID, wenn `LEAST(time, processed_at)` mehr als Aufbewahrung plus Sicherheitsabstand (`Sync:Cleanup:SafetyMargin`, 1 Tag, mindestens `Sync:ClockAheadTolerance` plus `Sync:RequestDeadline`) zurückliegt. Angewendete Löschungen eines Wurzel-Datensatzes bleiben bis zur Löschung des Kontos, aus ihnen kommt `removedByOwnAccount` ([Entfernte Bereiche](#entfernte-bereiche)); ebenso bleiben die Zeilen in `sync.departures`, die kein Schritt des Laufs anfasst ([Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)).
4. Beiträge in der Reihenfolge ihrer Registrierung, in der Zeit, die die Schritte 2 und 3 übrig lassen: zuerst `StaleAccountDeletionContributor` der API, der hängengebliebene Kontolöschungen abschließt ([Kontolöschung](#kontolöschung)), danach die der Datentypen, derzeit `CheckedItemsCleanupContributor` der Einkaufsliste ([Beiträge der Datentypen](#beiträge-der-datentypen)). Wirft ein Beitrag eine Exception, die weder eine Störung der Datenbank noch ein Abbruch des Laufs (durch den Aufrufer oder die Zeitgrenze) ist, loggt der Lauf `SyncCleanupFailed` und macht mit dem nächsten Beitrag weiter.
5. Ehemalige Mitgliedseinträge: Bereiche mit ehemaligen Einträgen liest der Lauf in Portionen zu `Sync:Cleanup:BatchSize` in der Reihenfolge ihrer ID und löscht je Bereich in einer eigenen Transaktion unter dessen Sperre jeden ehemaligen Eintrag, auf den kein Datensatz des Bereichs mehr verweist, mit derselben Prüfung wie beim Ende einer Mitgliedschaft (`SyncMemberEntries`, [Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)); hat er einen gelöscht, steigt die Version des Bereichs um eins, und die Transaktion meldet seine aktiven Mitglieder ([Betroffene Konten](#betroffene-konten)). So verschwinden Einträge, deren letzter Verweis erst nach dem Ende der Mitgliedschaft weggefallen ist. Gibt der Bereich die Sperre nicht rechtzeitig her (`Sync:LockTimeout`, auch nach den Wiederholungen), bleibt er bis zum nächsten Lauf liegen. Ein fester Schritt des Kerns statt eines Beitrags: Mitgliedseinträge ändert nur der Kern.
6. Einladungen in Portionen zu `Sync:Cleanup:BatchSize`, jede in einer eigenen Transaktion, bis eine Portion leer bleibt. Entfernt wird eine Einladung, deren Ablauf mehr als `Sync:Membership:EndedInvitationRetention` (1 Tag) zurückliegt, eine beendete erst dann ([Mitgliedschaft](#mitgliedschaft)). Ein fester Schritt des Kerns statt eines Beitrags: `sync.invitations` ändert nur der Kern.
7. Namen der Mitgliedseinträge: Aktive Mitgliedseinträge, deren Name vom Anzeigenamen ihres Kontos abweicht, liest der Lauf in Portionen zu `Sync:Cleanup:BatchSize` in der Reihenfolge ihrer ID und übernimmt den Namen je Eintrag in einer eigenen Transaktion, mit derselben Einheit wie nach dem Setzen des Namens (`SyncAccountLifecycle.UpdateMemberNameAsync`: Sperre erst des persönlichen Bereichs des Kontos, dann des Bereichs des Eintrags, neue Version und Meldung an die aktiven Mitglieder, [Bereiche und Mitglieder](#bereiche-und-mitglieder)). So holt er Übernahmen nach, die an einer Störung gescheitert sind. Gibt eine der beiden Sperren nicht rechtzeitig nach (`Sync:LockTimeout`, auch nach den Wiederholungen), bleibt der Eintrag bis zum nächsten Lauf liegen. Ein fester Schritt des Kerns statt eines Beitrags: Mitgliedseinträge ändert nur der Kern, und nach allen Beiträgen hält eine Störung hier keinen von ihnen auf.
8. `SyncCleanupCompleted` mit der Dauer, der Zahl entfernter Löschmarkierungen, Kommando-IDs, Datensätze (Summe der Beiträge), ehemaliger Mitgliedseinträge und Einladungen und der Zahl der Mitgliedseinträge mit übernommenem Namen.

Eine Störung der Datenbank, jede andere Exception eines eigenen Schritts und ein Abbruch durch den Aufrufer (Host, Test, Steuer-App) beenden den Lauf mit `SyncCleanupFailed`; als Exception gibt `RunAsync` nur den Abbruch durch den Aufrufer weiter. Erreicht er seine Zeitgrenze, endet er ohne Exception, aber mit `SyncCleanupStopped` (Warning, mit denselben Zahlen wie `SyncCleanupCompleted`) statt `SyncCleanupCompleted`; den Rest erledigt der nächste Lauf. Jeder Schritt ist wiederholbar, und die Untergrenze steigt nur. Zeitplan und Lease folgen dem `TimeProvider` (in Tests der gestellten Uhr), die Zeitgrenze eines Laufs der Echtzeit. Logs, Metriken und Span des Laufs: [telemetry.md](telemetry.md#abgleich).

Warum nichts Gelöschtes wiederkommt:

- Ein Kommando, dessen `time` mehr als 45 Tage vor der Uhr des Servers liegt, lehnt der Server als `tooOld` ab ([Konfliktregeln](#konfliktregeln)).
- Eine Kommando-ID verschwindet erst, wenn `LEAST(time, processed_at)` älter ist als Aufbewahrung plus Sicherheitsabstand. Ein übernommenes Kommando hatte `time` höchstens 5 Minuten (`Sync:ClockAheadTolerance`) nach `processed_at`, sendet ein Gerät es nach dem Entfernen seiner ID erneut, ist es also `tooOld`. Der Sicherheitsabstand deckt zusätzlich die Frist einer Anfrage (`Sync:RequestDeadline`) ab: Der Server prüft `time` gegen seine Uhr unmittelbar vor der Verarbeitung des Kommandos und speichert die Kommando-ID bis zu dieser Frist später, womöglich erst nach einem Lauf, der die alte ID entfernt hat.
- `setFields` und `delete` legen nie etwas an, eine fehlende Löschmarkierung bringt deshalb keinen Datensatz zurück. Anlegen könnte ihn nur das ursprüngliche `create`, und das ist dann schon verarbeitet (`alreadyProcessed`, solange der Server seine Kommando-ID kennt) oder zu alt (`tooOld`). Ebenso entsteht ein Bereich nur mit dem ursprünglichen `create` seines Wurzel-Datensatzes.
- Abgelehnte und ignorierte Kommandos hatten keine Wirkung, ihre erneute Prüfung nach dem Entfernen der ID ist unschädlich.

| Einstellung | Standard | Erlaubt |
| --- | --- | --- |
| `Sync:Retention` | `45.00:00:00` | `00:01:00` bis `3650.00:00:00`; zugleich die Grenze für `tooOld` |
| `Sync:Cleanup:Enabled` | `true` | `false` schaltet den geplanten Lauf ab |
| `Sync:Cleanup:InitialDelay` | `00:01:00` | `00:00:00` bis `1.00:00:00` |
| `Sync:Cleanup:Interval` | `1.00:00:00` | `00:01:00` bis `7.00:00:00` |
| `Sync:Cleanup:BatchSize` | 1000 | 1 bis 100.000; Zeilen je Anweisung, Bereiche je Abfrage der Löschmarkierungen, abgehakte Artikel je Abfrage, Konten je Abfrage hängengebliebener Kontolöschungen, Bereiche je Abfrage ehemaliger Mitgliedseinträge, Mitgliedseinträge je Abfrage abweichender Namen |
| `Sync:Cleanup:SafetyMargin` | `1.00:00:00` | `00:00:00` bis `30.00:00:00`, mindestens `Sync:ClockAheadTolerance` plus `Sync:RequestDeadline` |
| `Sync:Cleanup:LeaseDuration` | `00:10:00` | `00:02:00` bis `1.00:00:00`; der Lauf endet eine Minute vorher |

Mit einem Wert außerhalb startet die API nicht. Verschachtelte Optionen wie `SyncOptions.Cleanup` prüft `ValidateDataAnnotations()` nur mit `[ValidateObjectMembers]` an der Eigenschaft; jede weitere verschachtelte Optionsklasse unter `Sync`, deren Grenzen als Attribute stehen, braucht es ebenso.

### Beiträge der Datentypen

Fachliches Aufräumen, etwa das Entfernen abgehakter Artikel, hängt ein Datentyp mit einer Klasse ein, die `ISyncCleanupContributor` (`Murmli.Backend.Sync.Cleanup`) umsetzt und mit `services.AddSyncCleanupContributor<T>()` registriert ist (scoped, je Lauf ein Scope). `RunAsync(SyncCleanupContext context, CancellationToken cancellationToken)` bekommt die Uhr des Laufs (`Now`, auf Millisekunden gekürzt) und die Portionsgröße (`BatchSize`) und meldet entfernte Datensätze gleich nach dem Entfernen mit `context.AddRemovedRecords(count)`, damit der Lauf sie auch zählt, wenn der Beitrag danach wirft oder abgebrochen wird ([telemetry.md](telemetry.md#abgleich)). Entfernt ein Beitrag Datensätze eines Datentyps, löscht er sie über den Kern, als Server, der schreibt ([Konfliktregeln](#konfliktregeln)), mit Löschmarkierung und neuer Version wie bei einem Gerät; seine Löschmarkierungen altern danach normal. Er beachtet den Abbruch zwischen seinen Portionen, macht nach jedem Ergebnis eines Schreibens, auch `failed`, mit dem nächsten Datensatz weiter, überspringt einen Datensatz, dessen Bereich die Sperre nicht rechtzeitig hergibt, bis zum nächsten Lauf und hat mit der Lease nichts zu tun. Eine Sperre, die nicht rechtzeitig frei wird, erkennt ein Beitrag an `exception.IsLockTimeout()` (`Murmli.Backend.Data.Extensions`, 55P03 in jeder Tiefe der inneren Exceptions): `SyncServerWriter.WriteAsync` liefert dafür kein Ergebnis, sondern wirft die Störung weiter ([Server als Schreiber](#server-als-schreiber)). Derzeit hängt die Einkaufsliste `CheckedItemsCleanupContributor` ein ([Einkaufsliste](#einkaufsliste)). Er liest die abgelaufenen Artikel in Portionen zu `Sync:Cleanup:BatchSize`, bis keine mehr kommen, und schließt bei einer Sperre, die nicht rechtzeitig frei wird, die ganze Liste und sonst jeden Artikel, den er nicht entfernt (Ergebnis außer `applied`), für den Rest des Laufs aus; der nächste Lauf versucht sie wieder. Ein sehr großer Rückstand abgehakter Artikel kann so den Rest der Zeitgrenze aufbrauchen, den Löschmarkierungen und Kommando-IDs übrig lassen; der Lauf endet dann mit `SyncCleanupStopped`, und spätere Läufe holen den Rest nach. Registriert ist er nach `StaleAccountDeletionContributor` ([Kontolöschung](#kontolöschung)), damit ein solcher Rückstand keine Kontolöschung aufhält. `StaleAccountDeletionContributor` löscht keine einzelnen Datensätze als Server, der schreibt, sondern ganze Bereiche eines Kontos samt ihren Datensätzen und beendet seine Mitgliedschaften in fremden Bereichen ([Kontolöschung](#kontolöschung)), zählt diese Datensätze nicht (meldet keine) und schiebt ein Konto auf, dessen Löschung an einer Sperre scheitert: Gibt ein eigener oder fremder Bereich des Kontos die Sperre nicht rechtzeitig her (`IsLockTimeout()`, auch nach den Wiederholungen), loggt er `StaleAccountDeletionDeferred` (2006, Warning, `UserId`), das Konto bleibt markiert, und der Beitrag macht mit dem nächsten Konto weiter; der nächste Lauf versucht es wieder. Scheitert nur `auth`, bleibt das Konto ebenso markiert (geloggt als `AuthUserDeletionFailed`), und der Beitrag macht mit dem nächsten Konto weiter. Je Konto aufgeschoben statt den Lauf zu beenden: Auf geteilten Bereichen halten auch die übrigen Mitglieder Sperren, und ein einzelner hängender Vorgang dort hielte sonst die Löschung aller übrigen Konten und die Schritte nach den Beiträgen bis zum nächsten Lauf auf.

`Name` nennt den Beitrag in der Metrik der entfernten Zeilen (`murmli.sync.cleanup.removed`, Tag `murmli.sync.cleanup.kind`, [telemetry.md](telemetry.md#abgleich)): in snake_case, unter allen Beiträgen eindeutig und weder `tombstones`, `processed_commands`, `former_member_entries` noch `invitations`, so heißen die Schritte des Kerns. Derzeit `stale_account_deletions` (`StaleAccountDeletionContributor`) und `checked_shopping_list_items` (`CheckedItemsCleanupContributor`).

## Kontolöschung

`DELETE /v1/users/me` löscht ein Konto samt seinen abgeglichenen Daten und den Verwaltungsdaten des Abgleichs ([#130](https://github.com/Murmli/MurmliV2/issues/130)); alle Schritte samt Löschvermerken und `auth` stehen in [authentication.md](authentication.md#konto-löschen). Für den Abgleich gilt:

1. Als Erstes markiert `SyncAccountLifecycle.MarkDeletingAsync` das Konto als „wird gelöscht“ (`identity.users.deletion_started_at`), in einer eigenen Transaktion unter der Sperre seines persönlichen Bereichs; setzt sie die Markierung, meldet dieselbe Transaktion `gone` für das Konto ([Betroffene Konten](#betroffene-konten)). Von da an antwortet `/v1/sync` mit 410 `account-gone` ([Fehler der ganzen Anfrage](#fehler-der-ganzen-anfrage)): Die API liest die Markierung beim Abruf des Kontos, der Kern in jeder Heads-Anweisung, auch im Schnappschuss des Lesepfads (sonst meldete eine Antwort die schon gelöschten eigenen Bereiche als nicht vom eigenen Konto entfernt), und beim Anlegen eines Wurzel-Datensatzes nach der Sperre des persönlichen Bereichs (Schritt 2 der [Konfliktregeln](#konfliktregeln)). Ein Anlegen, das die Sperre vor der Markierung hielt, ist festgeschrieben, bevor die Markierung greift; sein Bereich wird in Punkt 2 mit den übrigen eigenen Bereichen gelöscht. Einen persönlichen Bereich legt der Kern für ein markiertes Konto nicht mehr an.
2. Danach löscht `SyncAccountLifecycle.DeleteOwnedScopesAsync` die eigenen geteilten Bereiche, je Bereich in einer eigenen Transaktion unter der Sperre des Bereichs: Gehört er nach der Sperre einem anderen Konto (ein angenommenes Angebot des Besitzes), löscht sie nichts, sonst meldet sie seine aktiven Mitglieder samt dem Konto und löscht ihn; Datensätze, Löschmarkierungen und Mitgliedseinträge folgen per `ON DELETE CASCADE`. Löschmarkierungen für die Datensätze braucht es nicht: Fehlende Bereiche erkennen Geräte über ihr Token, und die Geräte des Kontos bekommen ohnehin 410.
3. Danach beendet `SyncAccountLifecycle.EndMembershipsAsync` die Mitgliedschaften des Kontos in fremden Bereichen ([#131](https://github.com/Murmli/MurmliV2/issues/131)). Erst nach Punkt 2 liest eine eigene Transaktion unter der Sperre des persönlichen Bereichs des Kontos die Bereiche aller seiner Mitgliedseinträge, aktiver wie ehemaliger. Der Beitritt hält dieselbe Sperre vom Lesen der Markierung bis zum Commit ([Beitritt](#beitritt)), so ist jeder Beitritt, der die Markierung noch ungesetzt gelesen hat, festgeschrieben und sein Eintrag dabei. Danach sperrt je Bereich eine eigene Transaktion nur diesen Bereich (fehlt er, gibt es nichts zu tun): Einen aktiven Eintrag macht sie wie das Entfernen eines Mitglieds ehemalig, ein offenes Angebot des Besitzes an das Konto endet in derselben Anweisung, und verweist kein Datensatz des Bereichs auf den Eintrag, löscht sie ihn sofort ([Ende einer Mitgliedschaft](#ende-einer-mitgliedschaft)); einen schon ehemaligen Eintrag ohne Verweis löscht sie ebenso, ohne auf den Aufräum-Lauf zu warten. Hat sich etwas geändert, steigt die Version des Bereichs um eins, und die Transaktion meldet die übrigen aktiven Mitglieder und das Konto selbst. Eine Zeile in `sync.departures`, eine Vorgangs-ID oder eine Änderung an Einladungen schreibt der Schritt nicht, er ist wiederholbar.
4. Erst nach der Löschung in `auth` löscht die API die Zeile in `identity.users`. Der persönliche Bereich, die verarbeiteten Kommandos des Kontos (auch die Löschungen von Wurzel-Datensätzen, die das Aufräumen sonst behält), seine Austritte (`sync.departures`) und was ein Abgleich parallel zur Markierung noch angelegt hat, folgen per `ON DELETE CASCADE`. Mitgliedseinträge des Kontos in fremden Bereichen sind nach Punkt 3 alle ehemalig und bestehen nur noch, solange ein Datensatz auf sie verweist, auch in Bereichen, die das Konto lange vorher verlassen hat; per `ON DELETE SET NULL` verlieren sie die Verbindung zum Konto. Bewusste Ausnahme von der Löschung der Nutzerdaten: Ihr letzter Anzeigename bleibt, die übrigen Mitglieder sehen ihn weiter in `members`, und Datensätze verweisen weiter auf den Eintrag; vom Namen und von den Datensätzen führt kein Weg mehr zum Konto. Fällt der letzte Verweis später weg, entfernt der Aufräum-Lauf den Eintrag ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)).

Gleichzeitige Vorgänge an der Mitgliedschaft:

- Beitritt und Annehmen eines Angebots durch das Konto selbst lesen seine Markierung unter der Sperre seines persönlichen Bereichs und lehnen nach der Markierung mit `accountGone` ab ([Beitritt](#beitritt), [Besitzwechsel](#besitzwechsel)).
- Nimmt ein Mitglied ein Angebot des Besitzers an, während dessen Konto gelöscht wird, und liest es die Markierung des Besitzers schon gesetzt, lehnt es mit `scopeNotFound` ab, und Punkt 2 löscht den Bereich. Hat es sie noch ungesetzt gelesen, hält es die Sperre des Bereichs bis zum Commit: Das Löschen in Punkt 2 wartet, findet danach einen anderen Besitzer und löscht nichts, und Punkt 3 macht den Eintrag des bisherigen Besitzers, nun mit `role: "member"`, ehemalig.
- Ein offenes Angebot des Besitzes rettet keinen Bereich: Punkt 2 löscht ihn samt Angebot.
- Entfernen eines Mitglieds und Punkt 3 warten auf die Sperre des Bereichs.

Bleibt die Löschung nach der Markierung stehen, schließen sie die nächste Anmeldung, ein erneutes `DELETE /v1/users/me` oder nach 10 Minuten der Aufräum-Lauf mit `StaleAccountDeletionContributor` ab ([authentication.md](authentication.md#konto-löschen)); gibt ein Bereich in Punkt 2 oder 3 seine Sperre dabei nicht rechtzeitig her, schiebt der Lauf das Konto bis zum nächsten Lauf auf ([Beiträge der Datentypen](#beiträge-der-datentypen)).

## Fallsammlung

Die Konfliktregeln liegen zusätzlich als gemeinsame Fallsammlung vor: Ausgangsstand, zwei Kommandos in beiden Reihenfolgen, erwartete Ergebnisse und erwarteter Stand. Die Tests des Backends und die Simulation der App ([#136](https://github.com/Murmli/MurmliV2/issues/136)) lesen dieselben Dateien. Je Fall eine JSON-Datei unter `src/sync-cases/` (JSON, damit keine Seite ein Paket braucht): `core/` mit den künstlichen Datentypen der Tests (`testNote` und der Einzel-Datentyp `testPreference` im persönlichen Bereich, `testBoard` als Wurzel mit `testCard` darin), `shopping/` mit der Einkaufsliste samt Reihenfolge der Kategorien, `shopping-ai/` mit den Regeln zu `aiPending` (eigener Bereich, weil der Test der App `shopping/` liest und verlangt, dass sie jedes erwartete Feld speichert), `account/` mit den Einstellungen und dem Profil des Kontos; die Fälle liegen in Unterordnern je Thema (`core/conflicts/`, `shopping/items/`, `shopping/category-order/`, `shopping-ai/marker/`, `account/settings/`, `account/profile/`), Dateien direkt im Ordner eines Bereichs sind keine Fälle (etwa `shopping/catalog.json`, `account/settings.json`). Die Simulation liest sie aus `../sync-cases`, von `src/app` aus.

```json
{
  "format": 1,
  "id": "core/conflicts/different-groups-both-stay",
  "rule": "https://github.com/Murmli/MurmliV2/issues/122 Je Feld gewinnt die spätere Zeit",
  "dataTypes": ["testBoard", "testCard"],
  "devices": { "phone": { "account": "alice" }, "tablet": { "account": "alice" } },
  "given": [
    { "device": "phone", "kind": "create", "dataType": "testBoard", "scope": "board", "record": "board", "at": -60000, "fields": { "title": "Groceries" } },
    { "device": "phone", "kind": "create", "dataType": "testCard", "scope": "board", "record": "card", "at": -50000, "fields": { "text": "milk", "done": false } }
  ],
  "race": [
    { "label": "amount", "device": "phone", "kind": "setFields", "dataType": "testCard", "scope": "board", "record": "card", "at": -2000, "fields": { "count": 2, "measure": "liter" } },
    { "label": "done", "device": "tablet", "kind": "setFields", "dataType": "testCard", "scope": "board", "record": "card", "at": -1000, "fields": { "done": true } }
  ],
  "expect": {
    "results": { "amount": { "status": "applied" }, "done": { "status": "applied" } },
    "records": [ { "dataType": "testCard", "record": "card", "fields": { "text": "milk", "done": true, "count": 2, "measure": "liter" } } ],
    "absent": []
  },
  "expectByOrder": {}
}
```

| Feld | Inhalt |
| --- | --- |
| `format` | Version des Formats, derzeit `1` |
| `id` | eindeutiger Name des Falls |
| `rule` | Link auf das Issue der Regel, dahinter ihr Wortlaut |
| `dataTypes` | `dataTypes` jeder Anfrage |
| `devices` | Geräte mit ihrem Konto |
| `given` | Ausgangsstand: Kommandos mit `device`, `kind`, `dataType`, `scope`, `record`, `at` und `fields` |
| `race` | genau zwei Kommandos wie in `given`, zusätzlich mit `label` |
| `expect` | `results`: je `label` das erwartete Ergebnis wie in der Antwort, ohne `commandId` (etwa `{ "status": "ignored", "cause": "lostToNewer" }`); `records`: Liste von `{ dataType, record, fields }`, Datensätze, die es am Ende gibt, verglichen nur in den genannten Feldern; `absent`: Liste von `{ dataType, record }`, Datensätze, die es am Ende nicht geben darf; `record` trägt jeweils einen symbolischen Namen |
| `expectByOrder` | optional, siehe unten |

- Symbolische Namen (`board`, `card`, `alice`) werden je Lauf zu frischen UUIDs bzw. Konten; derselbe Name ergibt in `scope` und `record` dieselbe UUID, bei einem Wurzel-Datensatz sind beide gleich. `$personal` steht für den persönlichen Bereich des Kontos, dessen Gerät das Kommando sendet; seine ID liefert der erste Abgleich des Geräts. In `record` steht `$personal` für den Datensatz eines Einzel-Datentyps im persönlichen Bereich (nur mit `scope` `$personal`), in `expect` und `expectByOrder` für den Datensatz mit der ID des persönlichen Bereichs eines der Konten des Falls.
- `at` sind Millisekunden relativ zur Uhr des Servers beim Start des Falls.
- Jedes Kommando geht in einer eigenen Anfrage seines Geräts.
- `given` enthält nur Kommandos, die nacheinander laufen, keine anderen Schritte.
- `race` enthält genau zwei Kommandos mit `label`, der Fall läuft in beiden Reihenfolgen, jede als eigener Lauf samt `given`.
- `expectByOrder` hat höchstens die Schlüssel `"<a>><b>"` und `"<b>><a>"` aus den beiden `label`. Der Schlüssel `"<a>><b>"` heißt: Das Kommando mit `label` a geht zuerst, dann b; `"done>amount"` also erst `done`, dann `amount`. Ein Eintrag hat die Form von `expect` und ersetzt für seine Reihenfolge jedes Mitglied von `expect`, das er nennt (`results`, `records`, `absent`), als Ganzes; die übrigen gelten weiter. Gebraucht wird das, wo gleiche Zeiten die Ergebnisse von der Reihenfolge abhängig machen.
- Den Endstand prüft je Konto ein frisches Gerät mit einem Abgleich ohne Token. Ein Datensatz aus `records` muss in mindestens einer dieser Antworten mit den erwarteten Werten stehen, einer aus `absent` in keiner.
- Eine spätere Version des Formats kann weitere Schritte bringen, wenn ein Fall sie braucht. Grenzen, Sprünge der Uhr und das Aufräumen prüfen eigene Tests mit kleinen Grenzen oder gesteuerter Uhr, keine Fälle.

Im Backend liest `SyncEndpointsCaseCollectionTests` jede Datei in den Unterordnern der Bereiche aus `CaseAreas` als eigenen Fall (in `src/backend`: `dotnet test --project Murmli.Backend.Api.Tests --filter-class "*SyncEndpointsCaseCollectionTests"`); das Testprojekt übernimmt `src/sync-cases/` in seine Ausgabe. Der Leser prüft zusätzlich, dass die Datei dem Format genau folgt (unbekannte oder doppelte Felder und fehlende Pflichtfelder lassen den Fall scheitern), dass `id` ihrem Pfad ohne `.json` entspricht und dass jedes Kommando aus `given` `applied` ist.

Entschieden, noch nicht gebaut: der Leser in der Simulation der App. Entfällt, sobald die Simulation aus [#136](https://github.com/Murmli/MurmliV2/issues/136) gebaut ist.

## Testumgebung

Die Tests des Backends laufen gegen ein echtes Postgres (Testcontainers) und `ApiHost` mit derselben Pipeline wie die API. Damit der Kern nichts über die Einkaufsliste weiß, laufen künstliche Datentypen mit, die es nur im Testcode gibt (`Murmli.Backend.Api.Tests/Infrastructure/TestDataTypes/`); ihre Tabellen liegen im Schema `synctest` und entstehen per handgeschriebenem DDL, nie per Migration ([database.md](database.md#abgleich)). Dieselben Datentypen sind für die Simulation der App ([#136](https://github.com/Murmli/MurmliV2/issues/136)) vorgesehen.

Der geplante Aufräum-Lauf ist in den Tests über `ApiHost` standardmäßig aus: `ApiHost` setzt `Sync:Cleanup:Enabled=false`, nur der Test des Zeitplans schaltet ihn ein; diese Tests starten `SyncCleanupRunner.RunAsync` selbst über `ApiHost.Services`. Die Tests in `Murmli.Backend.Aspire.Tests` starten die echte API über den AppHost, dort ist er eingeschaltet. Mit `testCleanupContributors: true` registriert `ApiHost` zwei Beiträge aus dem Testcode: einen, der wirft, und einen, der drei entfernte Datensätze meldet, ohne Daten anzufassen; mit `cleanupContexts` einen, der den Kontext jedes Laufs in die übergebene Liste schreibt; mit `waitingCleanupContributor: true` einen, der bis zur Zeitgrenze des Laufs wartet; mit `disturbedCleanupContributor: true` einen, der mit einer Störung der Datenbank (`TimeoutException`) scheitert und den Lauf als `failed` beendet; mit `cleanupCancellation` einen, der zwei entfernte Datensätze meldet und den Lauf dann über die übergebene `CancellationTokenSource` abbricht. Nur Tests mit `waitingCleanupContributor: true` warten die Zeitgrenze ab, mit `Sync:Cleanup:LeaseDuration=00:02:00` (dem kleinsten erlaubten Wert) eine Minute in Echtzeit.

`ApiHost` hebt die Rate-Limits weit über die Last der Tests an, auch die des Teilens; nur die Tests der Rate-Limits in `SyncEndpointsLimitTests` und `SharingLimitTests` und die Zählung abgewiesener Anfragen in `SyncEndpointsTelemetryTests` setzen kleine Werte. Ebenso hebt es die Live-Verbindungen je Konto (`Sync:Live:MaxConnectionsPerAccount=1000`) und den Verbindungsaufbau je Gerät (`Sync:RateLimits:LiveConnectsPerDevicePerMinute=1000000`) an; nur die Tests der Grenzen in `LiveEndpointsTests` und die Zählung in `LiveEndpointsTelemetryTests` setzen kleine Werte. Die Basis der Einladungslinks setzt es auf `https://invite.test`. Ebenso hebt es die Änderungen des Anzeigenamens je Tag an (`Sync:MaxDisplayNameChangesPerDay=1000`), nur Tests der Grenze in `UserEndpointsTests` setzen kleine Werte. Die Rate-Limits laufen in Echtzeit und folgen nicht dem `TimeProvider`; kein Test wartet ein `Retry-After` ab, weil ein Fenster mindestens eine Minute dauert.

Den Live-Kanal öffnen Tests über `SyncTestDevice.OpenLiveAsync`, das einen `LiveStream` (`Murmli.Backend.Api.Tests/Infrastructure`) liefert: Er liest die Rahmen im Hintergrund und gibt Ereignisse und Kommentare einzeln heraus. Ströme, die das Herunterfahren des Hosts überdauern sollen, öffnen Tests mit `ownHttpClient: true` über einen eigenen `HttpClient`, denn der Client von `ApiHost` endet mit dem Host. Tests, die Höchstdauer oder Lebenszeichen abwarten, setzen sie auf wenige Sekunden. `ApiHost.StartAsync` kehrt erst zurück, wenn das Mithören des neuen Hosts auf seine Meldungen wartet (gezählt in `pg_stat_activity` über den `application_name` `murmli-live-listener`), sonst erreichte eine Änderung direkt nach dem Start keinen Strom, und der Anstoß nach dem ersten `LISTEN` überraschte einen Test, der inzwischen einen Strom geöffnet hat. `DatabaseAdministration.TerminateLiveListenerAsync` beendet die Verbindung des Mithörens aller Hosts einer Datenbank, für Tests des Wiederverbindens. Tests, die prüfen, dass kein `changed` kommt, warten länger als das Fenster des Zusammenfassens und belegen mit einer weiteren Änderung, dass der Strom noch Anstöße empfängt. Das Mithören bearbeitet die Meldung einer Änderung asynchron nach dem Commit, womöglich erst, nachdem die Anfrage schon geantwortet hat, und die Anstöße des ersten Abgleichs und eines Beitritts haben kein Gerät als Absender: Ein Strom, der direkt nach einer solchen Änderung öffnet, kann noch ihren Anstoß bekommen. Tests, die Anstöße zählen, prüfen, dass kein `changed` kommt, ein bestimmtes nächstes Ereignis erwarten (etwa `closing`) oder messen, wann ein `changed` ankommt, öffnen ihre Ströme deshalb vor einer solchen Änderung, sodass ihr Anstoß sicher ankommt und der Test ihn liest bzw. mitzählt, oder kommen ohne sie aus (beides etwa mit `SignInAsync` und `firstSync: false`). Sollen sie den Anstoß nicht sehen, öffnen sie ihre Ströme erst nach `LiveSteps.WaitForEarlierNudgesAsync`. Das wartet, bis der Strom eines weiteren Kontos den Anstoß einer eigenen Änderung bekommt; weil Postgres die Meldungen in der Reihenfolge der Commits zustellt, hat das Mithören dann alle früheren bearbeitet. Weil diese Verbindung selbst in die Metriken des Live-Kanals eingeht, nutzen es nur Tests, die Ereignisse ihrer Ströme prüfen; Tests dieser Metriken öffnen ihre Ströme vor den Änderungen; müssen sie belegen, dass das Mithören alle früheren Meldungen bearbeitet hat, tun sie das auf dieselbe Weise mit dem ersten Abgleich eines weiteren Kontos, dessen Strom schon offen ist.

Als Server schreiben Tests mit `ApiHost.WriteAsServerAsync`, das `SyncServerWriter` in einem eigenen Scope auflöst.

Wie in Produktion legt der erste Abgleich jedes Kontos auch in Tests die erste Einkaufsliste an, weil `AddApi()` ihren Beitrag registriert. Ebenso schreibt er das Profil des Kontos ([Anzeigename des Kontos](#anzeigename-des-kontos)) und erhöht dabei die Version des persönlichen Bereichs, der nach dem ersten Abgleich deshalb Version 1 hat. Tests, die nur künstliche Datentypen nennen, sehen beides nie; `TestNoteQueries.ReadProcessedCommandsAsync` lässt alle verarbeiteten Kommandos der Datentypen `shoppingList` und `accountProfile` aus, darunter die der ersten Liste und des Profils.

Das Testprojekt der API setzt den Laufzeitschalter `System.IO.Compression.UseStrictValidation`, damit eine gzip-Antwort ohne Trailer dort scheitert, statt dass `GZipStream` sie still als vollständig liest; der Schalter muss bleiben.

`testNote` liegt im persönlichen Bereich (`personal`), höchstens 50 je Bereich (`Sync:DataTypes:testNote:MaxRecordsPerScope`):

| Feld | Rolle | Wert |
| --- | --- | --- |
| `title` | eigene Gruppe, Pflicht bei `create` | Text, 0 bis 100 UTF-16-Einheiten |
| `color` | Gruppe `style` mit `weight` | `red`, `green`, `blue` oder `null` |
| `weight` | Gruppe `style` mit `color` | Zahl über 0 bis 100 mit höchstens 1 Nachkommastelle, oder `null` |
| `pinned` | Feld des Servers, an Geräte | `true` oder `false`, beim Anlegen ohne Angabe `false`; setzen darf es nur der Server als Schreiber ([Server als Schreiber](#server-als-schreiber)) |

Regeln von `testNote`, ausgelöst über `title`:

| `title` | Ergebnis |
| --- | --- |
| `rule-reject` | `rejected` mit `invalid` |
| `rule-ignore` | `ignored` mit `lostToNewer` |
| `rule-fail` | `failed`, die Regel wirft eine Exception |

`testBoard` ist die Wurzel geteilter Bereiche der Art `testBoard` (ID gleich Bereichs-ID), höchstens 5 eigene je Konto (`Sync:DataTypes:testBoard:MaxOwnedScopesPerAccount`), höchstens 42 Personen je Bereich (`Sync:DataTypes:testBoard:MaxMembersPerScope`), `title` als Bezeichnung in der Vorschau einer Einladung, ein Datensatz je Bereich (der Wurzel-Datensatz selbst):

| Feld | Rolle | Wert |
| --- | --- | --- |
| `title` | eigene Gruppe, Pflicht bei `create` | Text, 0 bis 100 UTF-16-Einheiten |

Regel von `testBoard`, ausgelöst über `title`: `rule-fail` ergibt `failed`, die Regel wirft eine Exception, auch beim Anlegen des Wurzel-Datensatzes.

`testCard` liegt in einem Bereich der Art `testBoard`, höchstens 50 je Bereich (`Sync:DataTypes:testCard:MaxRecordsPerScope`):

| Feld | Rolle | Wert |
| --- | --- | --- |
| `text` | eigene Gruppe, Pflicht bei `create` | Text, 1 bis 100 UTF-16-Einheiten |
| `count` | Gruppe `amount` mit `measure` | Zahl über 0 bis 1000 mit höchstens 3 Nachkommastellen, oder `null` |
| `measure` | Gruppe `amount` mit `count` | `piece`, `liter` oder `null` |
| `done` | eigene Gruppe | `true` oder `false`, beim Anlegen `false` |
| `changedBy` | Feld des Servers, an Geräte | Mitglieds-ID der Person, deren Änderung zuletzt übernommen wurde, auch beim Anlegen (`ActingMemberOnApply`) |
| `createdBy` | Feld des Servers, nie an Geräte | Mitglieds-ID der Person, die angelegt hat (`ActingMemberOnCreate`), wie der Ersteller eines Artikels |
| `doneBy` | Feld des Servers, an Geräte | Mitglieds-ID der Person, die `done` auf `true` gesetzt hat, bei `false` `null`; gesetzt von der Regel des Datentyps |
| `createdAt` | Feld des Servers, an Geräte | `time` des `create` (`CommandTimeOnCreate`) |

Eine Karte löscht nur der Besitzer (`MinimumRole`).

`testPreference` ist ein Einzel-Datentyp im persönlichen Bereich (`SingletonInScope`, ID gleich Bereichs-ID, nie gelöscht):

| Feld | Rolle | Wert |
| --- | --- | --- |
| `tags` | eigene Gruppe, Pflicht bei `create` | Liste von Schlüsseln aus `red`, `green` und `blue` |
| `muted` | eigene Gruppe | `true`, `false` oder `null`, beim Anlegen ohne Angabe `null` |

Mitgliedschaften legen Tests nur über die Endpunkte des Teilens an (Anfragen in `SharingRequests`): Mitglieder treten über eine Einladung bei (`SharingSteps.AddMemberAsync`), Verlassen, Entfernen, Beenden des Teilens und Angebote des Besitzes laufen ebenso über die Endpunkte. Einen ehemaligen Eintrag (Zustand `former`) legt `SharingSteps.AddFormerMemberAsync` an: Beitritt, eine Karte des Mitglieds, die auf den Eintrag verweist, dann Verlassen; ohne Verweis entfernte das Verlassen den Eintrag sofort. Die Rolle `readOnly`, die kein Vorgang erzeugt, setzt `DatabaseAdministration.SetMemberRoleAsync` an einem beigetretenen Mitglied, zusammen mit der Erhöhung der Version des Bereichs.

Ein Konto von vor dem Anzeigenamen stellen Tests mit `DatabaseAdministration.ClearDisplayNameAsync` nach, das nur `identity.users.display_name` leert (nicht abgeglichen).

### Simulationsumgebung

Gegen diese Umgebung läuft die Simulation der App ([#136](https://github.com/Murmli/MurmliV2/issues/136)): ein Postgres (Testcontainers, `postgres:18`), zwei Instanzen der API an derselben Datenbank und eine Steuer-App, alles im Testprojekt der API, ohne Aspire, Node, `auth` und Azure. Start mit einem Befehl, in `src/backend` (braucht Docker): `dotnet test --project Murmli.Backend.Api.Tests --explicit only --filter-method "*ServeEnvironment_UntilCancelled_KeepsRunning"`.

Der explizite Test `SyncSimulationEnvironmentTests.ServeEnvironment_UntilCancelled_KeepsRunning` schreibt nach dem Start zwei Zeilen `export …` für die Shell der Simulation und hält die Umgebung, bis Strg+C sie beendet; `dotnet test` meldet den Lauf dann als abgebrochen (Exit-Code 3), das ist erwartet. Die Zeilen gehen direkt auf die Konsole, denn Ausgaben über `ITestOutputHelper` zeigt `dotnet test` erst nach dem Ende eines Tests, auch mit `--show-live-output on`. Ohne `--explicit` (Standard `off`) überspringt `dotnet test` den Test, auch in der CI; mit `--explicit on` liefe er neben allen übrigen Tests, und der ganze Lauf wartete auf Strg+C.

| Variable | Richtung | Inhalt |
| --- | --- | --- |
| `SYNC_SIMULATION_API_URLS` | Ausgabe | Adressen beider Instanzen (`http://127.0.0.1:<port>`), durch Komma getrennt |
| `SYNC_SIMULATION_CONTROL_URL` | Ausgabe | Adresse der Steuer-App |
| `SYNC_SIMULATION_RETENTION` | Eingabe, optional | `Sync:Retention` beider Instanzen als `hh:mm:ss`, Standard `01:00:00`, mindestens `00:01:00`; kürzer als ein Lauf, damit `tooOld` und mit `POST /cleanup` die Untergrenze vorkommen |

Beide Instanzen sind `ApiHost` mit den künstlichen Datentypen (Pipeline nur über `UseApi()`) und starten nacheinander: Führen zwei Sitzungen das DDL der Testtabellen gleichzeitig aus, scheitert eine mit 23505. Sie teilen eine Uhr (`FakeTimeProvider`), die beim Start auf der Echtzeit steht (auf Millisekunden gekürzt) und danach stillsteht, bis die Steuer-App sie verstellt. Anders als in den übrigen Tests gelten `Database:MaxRetryCount=10` und `Database:MaxRetryDelay=00:00:00.200`, weil Schnappschuss und Zurücksetzen die Verbindungen im Pool beenden, sowie `Sync:Cleanup:SafetyMargin=00:10:00`, damit bei kurzer Aufbewahrung auch Kommando-IDs aufgeräumt werden, und die Konsole loggt wie in Azure erst ab `Warning`. Den geplanten Aufräum-Lauf schaltet `ApiHost` ab (`Sync:Cleanup:Enabled=false`, [Testumgebung](#testumgebung)), die Simulation startet ihn mit `POST /cleanup`. Die Rate-Limits beider Instanzen liegen wie in allen Tests über `ApiHost` weit über der Last der Simulation ([Testumgebung](#testumgebung)).

Die Steuer-App (`SyncSimulationControlApp`) ist eine eigene Web-App auf `127.0.0.1` im Testcode, nie Teil von `UseApi()`, ohne Anmeldung. Bodys sind JSON (`Content-Type: application/json`), Zeiten ganze Unix-Millisekunden. Fehler haben keinen Body.

| Endpunkt | Body | Antwort |
| --- | --- | --- |
| `GET /environment` | – | `{ "apiUrls": [...], "serverTime": ..., "databaseIdentity": "..." }`: Adressen beider Instanzen, Uhr des Servers, aktuelle Kennung der Datenbank |
| `POST /tokens` | `{ "subject": "user-1" }` | `{ "token": "..." }`: JWT wie aus `TestTokens` mit dem Schlüssel dieses Starts, `sub` gleich `subject`, `iat` aus der Uhr des Servers (auf Sekunden gekürzt), `nbf` und `exp` aus der Echtzeit, eine Stunde gültig; ohne `subject` 400 |
| `POST /clock` | `{ "advanceMilliseconds": n }` oder `{ "setUnixMilliseconds": t }` | `{ "serverTime": ... }`: stellt die gemeinsame Uhr vor oder zurück, `n` darf negativ sein; beide oder keins der Felder oder ein Ziel vor 1970 oder nach dem Jahr 9999 ergeben 400 |
| `POST /cleanup` | – | 204, sobald ein Aufräum-Lauf der ersten Instanz (`SyncCleanupRunner.RunAsync`) zu Ende ist, auch wenn er nichts getan hat: Scheitert ein Schritt, steht `SyncCleanupFailed` auf der Konsole der Instanz; hält ein anderer Lauf die Lease, loggt sie nur `SyncCleanupSkipped` (Information), das ihre Konsole nicht zeigt, weil sie erst ab `Warning` loggt ([Aufbewahrung und Aufräumen](#aufbewahrung-und-aufräumen)) |
| `POST /server-writes` | `{ "subject": "user-1", "command": { "kind": "create", "scopeId": "...", "dataType": "testNote", "recordId": "...", "fields": { "title": "..." } } }` | 200 mit `{ "status": ..., "reason": ..., "cause": ... }` (fehlende Werte `null`): schreibt über `SyncServerWriter.WriteAsync` der ersten Instanz im Namen des Kontos von `subject`, mit einer neuen Kommando-ID und ohne Bedingung ([Server als Schreiber](#server-als-schreiber)); `fields` fehlt bei `delete`. Fehlt `subject`, `command` oder eines von `kind`, `scopeId`, `dataType` und `recordId`, 400; gibt es zu `subject` kein Konto, 404 |
| `POST /snapshots/{name}` | – | 204: sperrt neue Verbindungen zur Datenbank (`ALTER DATABASE … WITH ALLOW_CONNECTIONS false`), beendet die bestehenden, kopiert sie per `CREATE DATABASE … TEMPLATE` nach `<datenbank>_<name>` und lässt danach wieder Verbindungen zu, auch wenn das Kopieren scheitert; ein Schnappschuss gleichen Namens wird ersetzt |
| `POST /snapshots/{name}/restore` | – | 204: ersetzt die Datenbank per `DROP DATABASE … WITH (FORCE)` und `CREATE DATABASE … TEMPLATE` durch den Schnappschuss und erneuert danach `sync.database_identity` wie ein Mensch nach dem Einspielen einer Sicherung ([database.md](database.md#abgleich)); ohne diesen Schnappschuss 404, die Datenbank bleibt unverändert |

`name` hat 1 bis 25 Zeichen aus `a` bis `z`, `0` bis `9` und `_`, sonst 400. Schnappschüsse bleiben bis zum Ende der Umgebung im Container.

Ein Konto legt `GET /v1/users/me` mit einem Token der Steuer-App an, vorher antwortet `/v1/sync` mit 410 `account-gone`. `DELETE /v1/users/me` löscht Konten wie in Produktion; anstelle von `auth` bestätigt `AuthServiceHttpMessageHandler` im Testcode jede Löschung. Danach legt ein Token desselben `subject` kein Konto an, solange sein `iat` (ganze Sekunden der gestellten Uhr) nicht nach dem Löschvermerk liegt, aber nur, solange es den Vermerk gibt: Die nächste Kontolöschung, gleich welchen Kontos, entfernt Vermerke, die nach der gestellten Uhr älter als 24 Stunden sind, und das Zurücksetzen auf einen Schnappschuss von vor der Löschung bringt einen Stand ohne den Vermerk zurück. Wie nach einer echten Löschung, nach der Better Auth eine neue ID vergibt, meldet sich die Simulation deshalb mit einem neuen `subject` an. Sobald die gestellte Uhr mehr als 24 Stunden nach einer Kontolöschung steht, ob nach einem großen oder nach mehreren kleinen Schritten, verwirft die Simulation außerdem jedes Token, das vor dieser Löschung für dasselbe `subject` ausgestellt wurde (in Produktion wäre es längst abgelaufen). Tokens gelten nur für die laufende Umgebung, weil der Schlüssel bei jedem Start neu entsteht, und eine Stunde in Echtzeit, unabhängig von der gestellten Uhr. Während Schnappschuss und Zurücksetzen pausiert die Simulation ihren Verkehr: Gegen die gelöschte Datenbank scheitern Anfragen ohne Wiederholung. Danach scheitert die erste Anweisung jeder Instanz an ihrer beendeten Verbindung vorübergehend, Npgsql leert den Pool, und die Execution Strategy verbindet neu. Das Mithören beider Instanzen verliert seine Verbindung ebenso, verbindet nach seiner Wartefolge neu ([Mithören](#mithören)) und stößt danach alle Verbindungen an; ohne die Sperre neuer Verbindungen meldete es sich zwischen dem Beenden und `CREATE DATABASE … TEMPLATE` wieder an, und das Kopieren scheiterte an der belegten Vorlage.

Entschieden, noch nicht gebaut: die Simulation, die gegen diese Umgebung läuft, samt Befehl für den ganzen Lauf. Entfällt, sobald die Simulation aus [#136](https://github.com/Murmli/MurmliV2/issues/136) gebaut ist.

### Gegenprobe

Eine Simulation, die nie scheitert, beweist nichts. Vor dem ersten Vertrauen in die Simulation und nach größeren Umbauten am Kern werden deshalb nacheinander drei Fehler am Server eingebaut; die Simulation muss jeden beim ersten Startwert finden, das Ergebnis gehört in [#136](https://github.com/Murmli/MurmliV2/issues/136). Die Fehler werden nur lokal eingebaut und nie committet:

1. Geänderte Datensätze fehlen im Abruf: in `SyncDataType<TRecord>.WriteRecordsAsync` (`Murmli.Backend.Sync/DataTypes/SyncDataType.cs`) `record.Version > afterVersion` durch `record.Version > afterVersion + 1` ersetzen.
2. Eine ältere Änderung überschreibt eine neuere: in `SyncDataType<TRecord>.ApplyChanges` die Bedingung `isNew || commandTime >= change.Group.GetChangedAt(typedRecord)` durch `true` ersetzen.
3. Ein wiederholt gesendetes Kommando wird ein zweites Mal ausgeführt: in `SyncCommandUnit.RunAttemptAsync` (`Murmli.Backend.Sync/Processing/SyncCommandUnit.cs`) das Ergebnis von `ClaimAsync` übergehen, statt bei einer vorhandenen Kommando-ID mit `ReadAlreadyProcessedAsync` zu antworten.

### Lasttests

Die Lasttests zu Datenmengen ([#137](https://github.com/Murmli/MurmliV2/issues/137)) messen die veröffentlichte API mit der CPU und dem Speicher der kleinsten Instanz in Azure gegen ein Postgres mit dem Verbindungslimit des Azure-Tarifs. Sie laufen nur auf Abruf, etwa nach Umbauten am Kern, und nie in der CI ([ci.md](ci.md)). Alle Szenarien, in `src/backend` (braucht Docker): `dotnet test --project Murmli.Backend.Api.Tests --explicit only --filter-class "*SyncLoadTests"`; ein einzelnes Szenario mit `--filter-method "*<Testname>"` statt `--filter-class`. Ohne einen der beiden Filter liefen die übrigen expliziten Tests mit, darunter `ServeEnvironment_UntilCancelled_KeepsRunning`, das bis Strg+C läuft.

Aufbau (Testcode in `Murmli.Backend.Api.Tests/Infrastructure/SyncLoad/`), gestartet vom ersten Szenario eines Laufs und von allen Szenarien des Laufs geteilt; sie laufen nacheinander, ohne andere Tests daneben:

1. `dotnet publish` von `Murmli.Backend.Api.Host` (Release mit `-p:UseAppHost=false`, nur die DLL ohne eigene ausführbare Datei) in ein temporäres Verzeichnis, eingebunden in einen Container aus `mcr.microsoft.com/dotnet/aspnet:11.0`; ein eigenes Image entsteht nicht.
2. Der Container der API hat 0,25 CPU und 512 MiB ohne Swap, so wie der AppHost die Container-App `api` anlegt. Er läuft mit der Konfiguration von Produktion bis auf: Pool der Datenbank mit `Database:MaxPoolSize=20` (Startwert aus [#140](https://github.com/Murmli/MurmliV2/issues/140), über denselben Weg wie in Azure, [database.md](database.md#verbindungspool)), Schlüssel der Test-Tokens (`TestTokens`), Rate-Limits weit über der Last (auch die des Teilens und für den Aufbau von Live-Verbindungen) samt der Höchstzahl der Live-Verbindungen je Konto (`Sync:Live:MaxConnectionsPerAccount`), kein geplanter Aufräum-Lauf (`Sync:Cleanup:Enabled=false`), eine Adresse für `auth`, die nie aufgerufen wird (die Lasttests löschen kein Konto), eine Basis der Einladungslinks (`Sharing:InvitationLinkBaseAddress`, `https://invite.test`) und erfundene Standards zu Abo und Credits (`Billing:Defaults`, [billing.md](billing.md#standards)), die in Produktion beide der AppHost setzt, und die Konsole wie in Azure erst ab `Warning`. Telemetrie exportiert der Container nicht: Logs von EF Core auf `Information` entstehen wie in Produktion, ohne Exporter formatiert und versendet sie aber niemand, und Spans und Metriken gehen nirgends hin; was das in Azure kostet, fehlt im gemessenen Verbrauch.
3. Postgres (`postgres:18`) im selben Docker-Netz mit 1 CPU, 2 GiB und den 35 Verbindungen von Burstable B1ms ([#140](https://github.com/Murmli/MurmliV2/issues/140)), ohne reservierte Verbindungen. Anders als in den übrigen Tests mit Testcontainers (`PostgresFixture`, dort schaltet `PostgreSqlBuilder` sie ab) sind `fsync`, `full_page_writes` und `synchronous_commit` eingeschaltet. Vor dem ersten Szenario prüft der Lauf diese Einstellungen, die 35 Verbindungen ohne reservierte sowie CPU und Speicher beider Container und gibt sie aus.
4. Jedes Konto legt der Lauf mit `GET /v1/users/me` an, Mitgliedschaften (nur in den Lasttests des Live-Kanals) über die Endpunkte des Teilens, alle übrigen Daten nur über `/v1/sync`, alles an der API im Container; die Inhalte kommen aus einem festen Startwert und den Schlüsseln aus `src/sync-cases/shopping/catalog.json`.

Scheitert der Start, entfernt der Lauf, was dieser Versuch schon angelegt hat (Container, Docker-Netz, Ausgabe von `dotnet publish`), und das nächste Szenario startet die Umgebung neu. Ebenso legt das nächste Szenario, das das größte Konto braucht, ein neues an, wenn das Anlegen scheitert; ein teilweise befülltes Konto bleibt dann in der Datenbank.

Gemessen werden CPU und Speicher des Containers der API nur von außen über die Stats-API von Docker, mit `Docker.DotNet.Enhanced` (dem Fork von Testcontainers mit dem Namensraum `Docker.DotNet`; das Paket `Docker.DotNet` nie daneben aufnehmen). Wer im Container misst (`docker exec`, Werte aus dem Prozess selbst), verbraucht dessen eigenes CPU-Kontingent. Jede Phase mit Messfenster (alle außer dem Wachstum) wartet erst `SYNC_LOAD_SETTLE_SECONDS` in Ruhe, liest dann den Verbrauch, wiederholt ihre Anfragen ohne Pause, bis `SYNC_LOAD_WINDOW_SECONDS` vorbei sind (die zuletzt begonnene läuft zu Ende), und liest erneut; gelesen wird nur an diesen beiden Rändern. Hat das Konto keinen Platz mehr für die nächsten Kommandos (Kosten je Kommando, Warteschlange), endet das Fenster früher, und alle Werte gelten für das kürzere Fenster (`windowSeconds`). Der CPU-Anteil ist die verbrauchte CPU-Zeit geteilt durch die Länge des Fensters und das Kontingent. Weil der Container dabei am Kontingent läuft, enthalten die Dauern Wartezeiten der Drosselung; vergleichbar sind vor allem die CPU-Millisekunden je Anfrage oder je Kommando. Speicher ist der Verbrauch ohne den freigebbaren Seiten-Cache (`inactive_file`), wie ihn `docker stats` zeigt. Nach jedem Messfenster und nach dem Befüllen und Leeren von Konten außerhalb der Fenster (größtes Konto, Löschungen, Wachstum), jeweils auch wenn eine Anfrage darin scheitert, prüft der Lauf, dass der Container noch läuft und nicht wegen Speichermangels beendet wurde (`OOMKilled`, Exit-Code 137).

| Test | Szenario |
| --- | --- |
| `Sync_FirstSyncOfLargestAccount_ReportsDurationSizesAndGzipCost` | erster Abgleich eines neuen Geräts für das größte Konto, mit und ohne gzip: Dauer, Größe komprimiert und unkomprimiert, CPU je Anfrage, Kosten von gzip als Unterschied der CPU je Anfrage |
| `Sync_NoChangePoll_ReportsDuration` | Abgleich ohne Änderungen mit aktuellem Token (Median, p95) |
| `Sync_SmallChange_ReportsWriterAndReaderDuration` | ein Gerät ändert den Namen eines Artikels, ein zweites holt das Delta |
| `Sync_TenConcurrentFirstSyncsOfLargestAccount_ReportsDurationAndMemory` | zehn gleichzeitige erste Abgleiche des größten Kontos gegen 512 MiB |
| `Sync_ManyDeletions_ReportsReturningAndFreshDevice` | ein zurückkehrendes Gerät nach dem Löschen aller Artikel (Delta mit allen Löschungen), danach ein neues Gerät, nachdem die Listen neu gefüllt sind (vollständiger Stand neben ebenso vielen Löschmarkierungen) |
| `Sync_CommandsPerRequestAndQueue_ReportsCostPerCommand` | Kosten je Kommando (Artikel anlegen) bei 1, 50 und 500 Kommandos je Anfrage und für eine Warteschlange über 500, abgearbeitet in Anfragen zu 500 |
| `Sync_CommandsAndDeletions_ReportsGrowthOfProcessedCommandsAndTombstones` | Wachstum von `sync.processed_commands` und `sync.tombstones` (`pg_total_relation_size`) je Anlegen, je Löschen und je Löschmarkierung, mit höchstens 5 Listen |

Das größte Konto hat `SYNC_LOAD_LISTS` Listen mit je `SYNC_LOAD_ITEMS_PER_LIST` Artikeln, im Standard die Grenzen für eigene Listen und Artikel je Liste (42 eigene Listen mit je 1.000 Artikeln, [Grenzen](#grenzen)); dieselben Werte gelten für die Löschungen und, mit höchstens 5 Listen, für das Wachstum.

| Variable | Standard | Wirkung |
| --- | --- | --- |
| `SYNC_LOAD_SEED` | `137` | Startwert der Inhalte (0 bis 2147483647) |
| `SYNC_LOAD_LISTS` | `42` | Listen des größten Kontos, der Löschungen und, höchstens 5, des Wachstums (1 bis 42) |
| `SYNC_LOAD_ITEMS_PER_LIST` | `1000` | Artikel je Liste dieser Konten und des Wachstums (1 bis 1000) |
| `SYNC_LOAD_QUEUE_COMMANDS` | `5000` | Kommandos der Warteschlange (501 bis 42000) |
| `SYNC_LOAD_SETTLE_SECONDS` | `30` | Ruhe vor jedem Messfenster in Sekunden (0 bis 3600) |
| `SYNC_LOAD_WINDOW_SECONDS` | `60` | Länge eines Messfensters in Sekunden (1 bis 3600) |

Ein ungültiger Wert lässt jedes Szenario des Laufs scheitern, bevor etwas startet; die Meldung nennt Variable und Bereich.

Ergebnisse stehen nur in der Ausgabe des Laufs: Zeilen `SyncLoad <szenario> <phase>: name=wert …` direkt auf der Konsole (Ausgaben über `ITestOutputHelper` zeigt `dotnet test` erst nach dem Test, siehe [Simulationsumgebung](#simulationsumgebung)), vorweg die Einstellungen von Postgres, das Image mit der Version der Laufzeit, die wirksamen Grenzen der Container und die Stellschrauben. Ein Mensch überträgt sie nach [Murmli/BackOffice#18](https://github.com/Murmli/BackOffice/issues/18) neben die Ergebnisse vom 2026-11-21; in dieses Repo gehören sie nie. Unterstützt der Docker-Daemon keine Grenzen für Swap (Warnung „No swap limit support“), gilt nur die Grenze für den Speicher; die Ausgabe zeigt dann `memorySwapBytes=-1`.

Die Tests prüfen nur Folgendes, nie Schwellen für Dauer oder Verbrauch:

1. Die Umgebung vor dem ersten Szenario, wie im dritten Punkt des Aufbaus oben, nachdem `dotnet publish` ohne Fehler endet.
2. Dass der Container der API überlebt, wie oben beschrieben.
3. Status 200 für jede Anmeldung mit `GET /v1/users/me` und jede Anfrage an `/v1/sync`.
4. In jedem Messfenster ohne Kommandos (erster Abgleich, ohne Änderungen, zehn gleichzeitige, zurückkehrendes und neues Gerät): entpackt gleich lange Antworten und den Inhalt der ersten Antwort nach den folgenden Punkten.
5. Vollständiger Stand (erster Abgleich, zehn gleichzeitige, neues Gerät): gzip genau dann, wenn die Anfrage es nennt, `coversAllScopes: true`, `SYNC_LOAD_LISTS` + 1 Blöcke (so viele wie Listen und persönlicher Bereich), jeder mit `fullState: true` und leerem `deletedRecords`, zusammen so viele Datensätze wie Listen und Artikel.
6. Ohne Änderungen: leeres `scopes` und das Token der Anfrage.
7. Zurückkehrendes Gerät: unkomprimiert, `SYNC_LOAD_LISTS` Blöcke, jeder mit `fullState: false`, leerem `records` und `SYNC_LOAD_ITEMS_PER_LIST` Einträgen in `deletedRecords`.
8. Kleine Änderung: für jede Umbenennung genau ein Ergebnis `applied`, danach für das zweite Gerät genau ein Block, der der Liste, mit `fullState: false`, einem Datensatz und leerem `deletedRecords`.
9. Kommandos (Listen anlegen, Befüllen, Leeren, Kosten je Kommando, Warteschlange): mindestens ein Ergebnis je Antwort, der Reihe nach zu den ersten Kommandos der Anfrage und jedes `applied` (die übrigen sendet der Lauf mit der nächsten); der erste Abgleich eines neuen Kontos liefert genau einen Block der Art `shoppingList`.
10. Wachstum: in den Listen des Kontos genau eine neue Zeile in `sync.processed_commands` je Kommando (Anlegen wie Löschen) und genau eine neue Zeile in `sync.tombstones` je Löschung.

### Verbindungen des Live-Kanals

Die Lasttests des [Live-Kanals](#live-kanal) ([#140](https://github.com/Murmli/MurmliV2/issues/140)) laufen in derselben Umgebung wie die übrigen (Aufbau oben, gestartet vom ersten Szenario eines Laufs), nacheinander und ohne andere Tests daneben, ebenso nur auf Abruf und nie in der CI. Alle Szenarien, in `src/backend`: `dotnet test --project Murmli.Backend.Api.Tests --explicit only --filter-class "*LiveLoadTests"`; ein einzelnes Szenario mit `--filter-method "*<Testname>"` statt `--filter-class`. Testcode in `Murmli.Backend.Api.Tests/Live/LiveLoadTests.cs` und `Murmli.Backend.Api.Tests/Infrastructure/LiveLoad/`.

Die Geräte laufen im Testprozess: ein gemeinsamer `HttpClient` für alle Ströme und Anfragen und je Gerät eine asynchrone Schleife ohne eigenen Thread, die die Zeilen des Stroms selbst liest, nicht über `LiveStream`: Der lässt den Test bei jedem Status außer 200, bei unbekannten Zeilen und beim Ende des Stroms vor einem erwarteten Ereignis scheitern, die Geräte zählen dagegen 429 und 503 und verbinden sich nach jedem Ende neu. Jedes Szenario, die Welle mit Ankündigung in jedem ihrer beiden Läufe, legt neue Konten an, öffnet `LIVE_LOAD_CONNECTIONS` Verbindungen und schließt sie an seinem Ende (die Welle mit Ankündigung am Ende jedes Laufs): Konten mit je 1 bis 3 Geräten (zufällig aus `SYNC_LOAD_SEED`), je Gerät eine Verbindung, höchstens 50 Konten oder Verbindungen gleichzeitig im Aufbau. Die Geräte verhalten sich wie die App ([Verhalten der App](#verhalten-der-app)): Nach `connected` und nach jedem `changed` starten sie eine Runde mit ihrem zuletzt erhaltenen Token, immer nur eine zugleich; Anstöße während einer Runde ergeben genau eine Folgerunde ([Steuerung der Runden](#steuerung-der-runden)), nach `closing` warten sie eine zufällige Zeit innerhalb von `reconnectWindowSeconds`, nach einem Ende ohne Ankündigung innerhalb von `liveReconnectWindowSeconds` aus ihrer letzten Antwort von `/v1/sync`; auf 429 und 503 warten sie bei Verbindung und Runde genau `Retry-After`, ohne Antwort des Servers eine zufällige Zeit bis zum nächsten Abstand der Folge 1, 2, 5, 10, 30, 60 s (danach bleibt es bei 60 s). Weil Docker dem Container der API bei jedem Start einen neuen Port gibt, schickt der Lauf jede Anfrage an dessen aktuelle Adresse.

| Test | Szenario |
| --- | --- |
| `Live_IdleConnections_ReportsMemoryAndCpu` | offene Verbindungen, die nur Lebenszeichen bekommen sollen: Speicher vor und nach dem Öffnen, danach ein Messfenster mit dem CPU-Anteil und der Zahl der Geräte, die sich seit dem Öffnen neu verbunden und abgeglichen haben (`reconnectedConnections`). Nur Lebenszeichen enthält das Fenster, solange Öffnen, `SYNC_LOAD_SETTLE_SECONDS` und `SYNC_LOAD_WINDOW_SECONDS` zusammen unter `Sync:Live:MaxDuration` (20 Minuten) bleiben; danach beendet der Server die ersten Verbindungen mit Fenster 0, und die Geräte verbinden sich samt Runde sofort neu |
| `Live_NudgeFanOut_ReportsDelay` | bei offenen Verbindungen ändern `LIVE_LOAD_WRITERS` Geräte gleichzeitig je einen Artikel in einer geteilten Liste mit `LIVE_LOAD_MEMBERS_PER_SCOPE` Mitgliedern: Verzögerung vom Absenden der Anfrage des Schreibers bis zum `changed` jedes Geräts der übrigen Mitglieder (Median, p95, Maximum; enthält die Verarbeitung der Anfrage bis zum Commit), Zahl der betroffenen Geräte ohne `changed` im Messfenster (`missedInWindow`), Zahl der betroffenen Geräte, die statt eines `changed` nach dem Ende ihrer Verbindung neu verbunden und abgeglichen haben (`reconnectedWithoutChanged`), CPU im Fenster samt der Runden der angestoßenen Geräte |
| `Live_ShutdownWave_ReportsReconnects` | `docker stop` des Containers der API mit 90 s bis zum Kill (wie die Frist der Container-App beim Beenden), danach startet derselbe Container neu; zwei Läufe, mit `Sync:Live:ShutdownReconnectWindowSeconds` aus `LIVE_LOAD_SHUTDOWN_WINDOW_SECONDS` und mit 0 (ohne Streuung) |
| `Live_KilledInstance_ReportsReconnects` | `docker kill` statt `docker stop`, also ohne Ankündigung, danach Neustart; die Geräte streuen über `liveReconnectWindowSeconds` |

Die Schreiber sind eigene Konten ohne offene Verbindung. Jeder teilt seine erste Liste über eine Einladung, über die die übrigen Mitglieder aus den Konten mit offenen Verbindungen beitreten, der Reihe nach verteilt, jedes Konto in höchstens einer Liste, denn ein `changed` nennt keine Liste und ließe sich sonst keinem Schreiber zuordnen; reichen diese Konten dafür nicht (`LIVE_LOAD_WRITERS` × (`LIVE_LOAD_MEMBERS_PER_SCOPE` - 1)), scheitert das Szenario vor dem Öffnen mit einer Meldung zu den drei Variablen. Vor dem Messfenster wartet der Lauf, bis jedes Gerät der Mitglieder ein `changed` nach dem Beginn des letzten Beitritts seiner Liste hat, danach 2 s (länger als `Sync:Live:NudgeCoalescingWindow`) kein weiteres und eine Runde mit 200 nach dem letzten, damit kein Anstoß eines Beitritts als Anstoß der Änderung zählt. Dann wartet es `SYNC_LOAD_SETTLE_SECONDS`. Das Fenster endet, sobald jedes betroffene Gerät nach seinem `changed` eine Runde mit 200 hat, spätestens nach `SYNC_LOAD_WINDOW_SECONDS`. Endet die Verbindung eines Geräts um einen Beitritt oder die Änderung herum nach `Sync:Live:MaxDuration`, verpasst es den Anstoß; dann zählt statt des `changed` ein `connected` mit einer Runde mit 200 nach dem Beginn des Beitritts bzw. der Änderung, denn diese Runde holt die Änderung.

Je Welle gibt der Lauf aus: Dauer bis zum Stopp und Exit-Code, die Zeit, bis alle Geräte wieder verbunden sind (ab `docker stop` oder `docker kill` und ab dem Neustart), Wiederverbindungen je Sekunde (Spitze und Mittel) sowie CPU-Anteil und Speicher vom Neustart bis zur letzten Wiederverbindung, dazu die Zahl der Geräte, die sich nicht wieder verbunden haben (`notReconnected`). Wieder verbunden ist ein Gerät mit dem ersten `connected` nach dem Neustart, auf das eine Runde mit 200 folgt. `Sync:Live:ShutdownReconnectWindowSeconds` setzt der Lauf als Umgebungsvariable des Containers; braucht ein Lauf einen anderen Wert, ersetzt er den Container vor dem Öffnen der Verbindungen durch einen neuen.

Jede Zeile außer `settings` nennt außerdem die gescheiterten Verbindungen und Runden ihrer Phase nach 429, 503 und ohne Antwort (`connect429`, `connect503`, `connectUnreachable`, `sync429`, `sync503`, `syncUnreachable`; bei den offenen Verbindungen `opening` bis zum Ende des Öffnens, `heartbeats` ab dann). Die Zeilen des Fan-out und der Wellen erscheinen vor der Prüfung, ob alle betroffenen Geräte erreicht bzw. wieder verbunden sind: `notReached` bzw. `notReconnected` nennt die fehlenden, die Verzögerungen gelten dann für die angekommenen `changed`, die Zeiten der Welle bis zur letzten Wiederverbindung.

| Variable | Standard | Wirkung |
| --- | --- | --- |
| `LIVE_LOAD_CONNECTIONS` | `1000` | Verbindungen je Szenario, bei der Welle mit Ankündigung je Lauf (1 bis 20000) |
| `LIVE_LOAD_WRITERS` | `10` | Schreiber und geteilte Listen des Fan-out (1 bis 1000) |
| `LIVE_LOAD_MEMBERS_PER_SCOPE` | `10` | Mitglieder je geteilter Liste, der Schreiber eingerechnet (2 bis 42) |
| `LIVE_LOAD_SHUTDOWN_WINDOW_SECONDS` | `60` | `Sync:Live:ShutdownReconnectWindowSeconds` des ersten Laufs der Welle mit Ankündigung (0 bis 3600) |

`SYNC_LOAD_SEED`, `SYNC_LOAD_SETTLE_SECONDS` und `SYNC_LOAD_WINDOW_SECONDS` gelten wie oben. Ein ungültiger Wert lässt jedes Szenario des Live-Kanals scheitern, bevor etwas startet; die Meldung nennt Variable und Bereich.

Ergebnisse stehen wie oben nur in der Ausgabe des Laufs (`SyncLoad <szenario> <phase>: name=wert …`, vorweg je Szenario die Variablen); ein Mensch überträgt sie nach [Murmli/BackOffice#18](https://github.com/Murmli/BackOffice/issues/18), in dieses Repo gehören sie nie.

Die Tests prüfen nur Folgendes, nie Schwellen für Dauer, Verzögerung oder Verbrauch:

1. Status 200 für jede Anmeldung mit `GET /v1/users/me`, jede Einladung und jeden Beitritt und `applied` für jede Änderung der Schreiber.
2. Jede Runde eines Geräts endet mit 200: 429 und 503 zählt der Lauf und wiederholt die Runde wie die App, jeder andere Status lässt das Szenario scheitern, ebenso beim Aufbau einer Verbindung.
3. Beim Öffnen bekommt jede Verbindung `connected` und danach eine Runde mit 200, innerhalb von 5 Minuten.
4. Fan-out: Vor dem Messfenster bekommt jedes Gerät der Mitglieder innerhalb von 2 Minuten ein `changed` nach dem Beginn des letzten Beitritts seiner Liste und danach Ruhe und eine Runde mit 200 wie oben beschrieben. Jedes Gerät, das eine Änderung betrifft, bekommt spätestens 2 Minuten nach dem Messfenster ein `changed` oder, wenn seine Verbindung um die Änderung herum nach `Sync:Live:MaxDuration` endete, nach dem Beginn der Änderung ein `connected` mit einer Runde mit 200 ([Endpunkt und Ereignisse](#endpunkt-und-ereignisse)); mindestens eines bekommt ein `changed`.
5. Wellen: Jedes Gerät ist nach dem Neustart wieder verbunden. Der Lauf gibt erst auf, wenn nach `reconnectWindowSeconds` der Welle plus 2 Minuten 2 Minuten lang kein weiteres Gerät wieder verbunden ist; eine langsame, aber fortschreitende Welle scheitert also nie.
6. Dass der Container der API überlebt, wie oben beschrieben, auch nach dem Neustart.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Zeitpunkte als ganze Unix-Millisekunden in UTC, Dauern als ganze Sekunden | Keine Zeitzonen beim Lesen, exakte Gleichheit. Verworfen: ISO-8601-Strings (Werte ohne Offset werden als Ortszeit gelesen, unterschiedliche Genauigkeit). |
| Geräte-ID im Header `Murmli-Device-Id` | Die Grenze je Gerät greift, bevor der Body gelesen wird, und das `GET` des Live-Kanals ([#125](https://github.com/Murmli/MurmliV2/issues/125)) nutzt denselben Header. Verworfen: Feld im Body. |
| Meldung an die betroffenen Konten per `pg_notify` in der Transaktion der Einheit, mit Konto-IDs | Postgres stellt sie nur nach dem Commit zu, und die Einheit kennt die betroffenen Konten unter ihrer Sperre, auch die, deren Einträge sie gerade beendet. Verworfen: Melden nach dem Commit durch den Aufrufer (ginge bei einem Abbruch zwischen Commit und Meldung verloren), die Bereichs-ID statt der Konten (jede mithörende Instanz müsste die Mitglieder lesen, entfernte fände sie nicht mehr). |
| Mithören auf einer eigenen Verbindung je Instanz, geklont per `CloneWithAsync` ohne Pool | `LISTEN` gilt für die Sitzung und belegt die Verbindung dauerhaft; aus dem Pool fehlte sie Anfragen und käme mit der Anmeldung am Kanal zurück. Der Klon übernimmt die Anmeldung der Datenquelle, in Azure Entra ID. Verworfen: eine eigene Verbindungszeichenfolge (ohne Entra), `ConfigureDataSource` (ersetzt die Entra-Anmeldung von Aspire, [database.md](database.md#verbindungspool)), ein Pooler im Transaktionsmodus (verliert die Sitzung samt `LISTEN`). |
| Selbstprüfung per eigener Meldung auf der Verbindung des Mithörens | Sie belegt Verbindung, Anmeldung am Kanal und Zustellung zugleich, auch nach einem Failover, bei dem die Verbindung offen scheint. Verworfen: eine leere Anfrage oder Keepalive (prüfen nur die Verbindung, nicht den Kanal). |
| Nach jedem Wiederverbinden alle Verbindungen der Instanz anstoßen, verteilt über `Sync:Live:UnannouncedReconnectWindowSeconds` | Postgres hebt Meldungen ohne Zuhörer nicht auf, ohne Anstoß sähen Geräte Änderungen aus dem Ausfall erst mit dem regelmäßigen Abruf. Ein Anstoß kostet je Gerät eine Runde. Verworfen: die Verbindungen beenden (jedes Gerät bräuchte zusätzlich einen Verbindungsaufbau). |
| Konten aus `gone` je Instanz merken, solange eine Verbindung höchstens dauert | Eine Verbindung, die ihr Konto vor der Markierung las, kann sich erst nach `gone` anmelden und bliebe sonst bis zur Höchstdauer offen. Verworfen: die Markierung nach dem Anmelden erneut lesen (eine Anweisung je Verbindungsaufbau, und `Connect` würde asynchron). |
| Je Verbindung höchstens ein wartender Anstoß, danach ein Fenster zum Zusammenfassen | Ein Anstoß trägt keine Daten, einer genügt bis zur nächsten Runde; so wächst bei langsamen Verbindungen kein Puffer, und viele Änderungen kurz hintereinander lösen nicht je eine Runde aus. Verworfen: eine Warteschlange je Verbindung. |
| Live-Kanal als Server-Sent Events über `GET /v1/sync/live` | Der Kanal trägt nur Anstöße vom Server zum Gerät, dafür genügt ein einfacher HTTP-Strom durch dieselbe Pipeline mit Anmeldung, Versionierung und Problem Details. Verworfen: WebSocket (Rückkanal unnötig, eigene Behandlung von Anmeldung und Fehlern), SignalR (eigenes Protokoll und Client in der App, Backplane für mehrere Instanzen). Der Pfad liegt unter `/v1/sync`, weil der Kanal Teil des Abgleichs ist. |
| Eigenes `IResult` statt `TypedResults.ServerSentEvents` | Dessen `SseFormatter` schreibt keine Kommentarzeilen, das Lebenszeichen soll aber kein Ereignis sein, das Parser an die App weiterreichen. |
| Bei erreichter Zahl je Konto die neue Verbindung abweisen, nie eine bestehende verdrängen | Zwei Geräte über der Grenze verdrängten sich sonst gegenseitig im Kreis. Ein Gerät, das sich neu verbindet, ersetzt nur seine eigene alte Verbindung. Abgewiesen als 429 `rate-limited` mit `Retry-After`, weil das Gerät nach dem Vertrag ([Verhalten der App](#verhalten-der-app)) ohnehin `Retry-After` abwartet; ein eigener Problemtyp brächte der App kein anderes Verhalten. |
| Token nur beim Verbinden prüfen, Höchstdauer mit Streuung unter 30 Minuten | Ein abgelaufenes oder gelöschtes Konto hält die Verbindung höchstens bis zur Höchstdauer, ohne dass der Strom das Token erneut lesen muss. Die Streuung verteilt das Wiederverbinden vieler Geräte, die gleichzeitig verbunden haben. Unter 30 Minuten, weil ein einzelner Bericht für gestreamte Antworten in Container Apps eine Grenze von 30 Minuten nennt. |
| Ende einer ersetzten Verbindung erst nach der Sperre der Registry signalisieren | Unter der Sperre liefe sonst Code des alten Stroms, und ein langsamer Strom hielte das Verbinden aller Konten der Instanz auf. |
| Rahmen der Anfrage tolerant, Kommandos streng | Ein Rollback der API darf neuere Apps nicht abweisen, deshalb ignoriert der Server unbekannte Felder im Rahmen. Unbekannte Felder eines Kommandos machen nur dieses ungültig, wie [#122](https://github.com/Murmli/MurmliV2/issues/122) es verlangt. Verworfen: überall ignorieren (widerspricht [#122](https://github.com/Murmli/MurmliV2/issues/122)), überall streng samt strengem Lesen des ganzen Bodys (ein einziges fehlerhaftes Kommando würde zur 400 der ganzen Anfrage, die die App endlos wiederholt). |
| Problemtypen als Tag-URI `tag:murmli.de,2026:<code>` in `type` | `type` ist nach RFC 9457 die eigentliche Kennung, Tag-URIs sind für Kennungen gedacht, die sich nicht abrufen lassen. Verworfen: nur der Statuscode (Zwischenstationen und das Framework liefern dieselben), eine Erweiterung `code`, `urn:`- oder `https:`-URIs. |
| Token binär mit fester Breite, base64url | Einfach zu prüfen, deterministisch. Verworfen: JSON-Map (größer, keine feste Reihenfolge), Versionen als LEB128 (etwas kleiner, mehr Parsen). |
| gzip nur für vollständige Stände, gesetzt von der Antwort selbst | Unabhängig von der Umgebung, ohne Wirkung auf den Live-Kanal. Antworten ohne vollständigen Stand bleiben unkomprimiert; hat ein Block den vollständigen Stand, komprimiert der Server auch die Änderungen anderer Bereiche derselben Antwort. Das ist vertretbar, denn BREACH braucht vom Angreifer gesteuerten Text und viele beobachtbare Antworten desselben Opfers; vollständige Stände der Bereiche eines anderen Kontos kann ein Mitglied nicht beliebig auslösen. Verworfen: die Middleware zur Antwortkompression von ASP.NET Core (ihre HTTPS-Prüfung kippt zwischen lokalem HTTP und den weitergereichten Headern in Azure, sie träfe den Ereignisstrom des Live-Kanals und bevorzugt zstd und br). |
| Antwort Block für Block in einen Puffer | Mit gzip liegt ein großer vollständiger Stand nur komprimiert im Speicher, unkomprimiert höchstens ein Block; die Verbindung zur Datenbank ist frei, bevor das Gerät die Antwort lädt. Verworfen: die Antwort erst als Objekte aufbauen (der ganze Stand als Objekte im Speicher), direkt in den Body der Antwort schreiben (Transaktion und Verbindung blieben bis zum Ende des Downloads offen, und nach den ersten gesendeten Bytes ließe sich der Lesepfad nicht mehr wiederholen). |
| `Accept-Encoding` streng gelesen, nur der Eintrag `gzip` zählt | Eine Antwort, die das Gerät nicht entpacken kann, kostet die ganze Runde, eine unkomprimierte liest jedes Gerät; dart:io nennt `gzip` immer ausdrücklich. Verworfen: `*` als gzip werten (RFC 9110 erlaubt es, kein Gerät braucht es), `x-gzip` wie `gzip` werten (RFC 9110 empfiehlt es, kein Gerät sendet es), fehlerhafte Einträge überspringen und den Rest werten. |
| Kein Header für die App-Version, nur der Problemtyp `app-version-unsupported` reserviert | Wie die App ihre Version nennt und welche Versionen gelten, entscheidet [#69](https://github.com/Murmli/MurmliV2/issues/69). Verworfen: Header und Mindestversionen schon jetzt. |
| `settings.maxRequestBytes` bindet das Gerät, die 413 ist nur ein Sicherheitsnetz | Eine 413 mit `Connection: close` kann bei dio als abgebrochene Verbindung ankommen. Verworfen: übergroße Bodys am Server bis zu einer zweiten, harten Grenze zu Ende lesen (eine Grenze mehr, darüber scheitert es trotzdem). |
| Rate-Limits nach dem Abruf des Kontos und vor dem Lesen des Bodys | Jede 429 trägt `UserId`, und ein Gerät in einer Schleife kostet nur den Abruf des Kontos, weder das Parsen des Bodys noch Abfragen des Abgleichs. Kommandos je Konto prüft der Server erst nach dem Lesen, weil erst dann ihre Zahl feststeht. Verworfen: Rate-Limits vor dem Abruf des Kontos (jede 429 ohne `UserId`), alle erst nach dem Parsen des Bodys (bis zu 1 MB JSON je abgewiesener Anfrage). |
| Kommandos je Konto als laufend nachgefüllter Eimer | Ein Konto an der Grenze sendet nach Minuten wieder, nicht erst nach einer Stunde. Eine Minute auf jedes `Retry-After` aufzuschlagen, damit es nie zu kurz ist, verkürzte die Wartezeit insgesamt nicht und verdoppelte sie bei kleinem Fehlbetrag. Verworfen: ein festes Fenster von einer Stunde (bis zu einer Stunde Stillstand). |
| Zähler der Rate-Limits im Speicher jeder Instanz | [#135](https://github.com/Murmli/MurmliV2/issues/135) nimmt hin, dass die Grenzen mit mehreren Instanzen je Instanz gelten; für den Schutz vor Schleifen und Missbrauch genügt das. Verworfen bis [#140](https://github.com/Murmli/MurmliV2/issues/140): Zähler über alle Instanzen. |
| Kern als eigenes Projekt `Murmli.Backend.Sync` in der Solution | Die künstlichen Datentypen der Tests erfüllen den Vertrag der Datentypen aus Testcode, ohne dass Sichtbarkeit für Tests erweitert wird, und die API nutzt ihn über die Grenze ihrer Assembly. Kein eigenes Paket und keine eigene Version ([#121](https://github.com/Murmli/MurmliV2/issues/121): „Keine eigene Bibliothek“ heißt kein eigenes Release). Verworfen: Ordner in der API (Vertrag intern), Prüfung nur über HTTP. |
| Datentypen per Definition mit Ausdrücken (`note => note.Title`) | Spalten stehen nur in der EF-Konfiguration, Typen und Gruppen prüft der Compiler bzw. der Start. Verworfen: Attribute an Entitäten (lägen in Data, das den Kern nicht kennt; Argumente nur Konstanten; `[MaxLength]` änderte die Spaltentypen der Migrationen), Feldgruppen als Complex Types (`item.Name.Value` in jeder Abfrage). |
| Eine Transaktion je Kommando, Claim zuerst | Was vor einer Störung übernommen wurde, bleibt übernommen; ein gleichzeitiges Duplikat wartet auf den Schlüssel und findet danach das Original. Verworfen: eine Transaktion um die ganze Anfrage (ein Retry wiederholte festgeschriebene Kommandos), Claim am Ende. |
| Kein Claim für Kommandos mit unbekannter Art oder unbekanntem Datentyp | In `sync.processed_commands` stehen so nur Arten und Datentypen, die der Server kennt, nie ein String beliebiger Länge, den ein Gerät gewählt hat. Wie ohne lesbare Pflichtfelder bekommt eine Wiederholung wieder `invalid`; kennt ein späterer Server Art und Datentyp, verarbeitet er sie neu, unschädlich, weil das Kommando vorher keine Wirkung hatte. Ein bekannter Datentyp, der nicht in `dataTypes` steht, ist ein fester Wert und bleibt gespeichert. Verworfen: solche Strings bis zu einer Höchstlänge speichern (weiter frei gewählte Inhalte in der Datenbank, eine Grenze ohne fachlichen Grund). |
| Unklarer Commit: Wiederholung über den Claim | `verifySucceeded` liefert immer `false`, die Wiederholung findet die festgeschriebene Kommando-ID und antwortet mit dem gespeicherten Ergebnis. Verworfen: eine Prüfabfrage mit dem berechneten Ergebnis (nicht testbar, falsch, wenn ein Duplikat dieselbe ID inzwischen festgeschrieben hat). |
| Lesen in einem Schnappschuss mit REPEATABLE READ | Die Versionen im Token passen zu den gelieferten Änderungen. Verworfen: Abfragen in READ COMMITTED. |
| Abruf ohne Änderungen mit einer Anweisung | Häufigster Fall ([#123](https://github.com/Murmli/MurmliV2/issues/123)): Abruf des Kontos plus eine Anweisung für Heads, Kennung der Datenbank und Markierung der Kontolöschung; nur die erste Anfrage eines Tages schreibt zusätzlich den Tag der letzten Anfrage. |
| Persönlicher Bereich und erste Liste erst beim ersten Abgleich, beim ersten Setzen des Anzeigenamens oder beim ersten Beitritt, in einer Transaktion | Konten von vor dem Abgleich und aus einer überlappenden alten Revision bekommen ihn ohne Migration. Melden sich zwei Geräte gleichzeitig zum ersten Mal an, entsteht genau eine Liste ([#141](https://github.com/Murmli/MurmliV2/issues/141)): Der eindeutige Index des persönlichen Bereichs reiht die ersten Abgleiche, nur der erste schreibt die Liste. `PUT /v1/users/me/display-name` legt ihn ebenso an, falls er fehlt, bevor es Namen und Profil unter seiner Sperre schreibt: So wartet es ein gleichzeitiges erstes Anlegen ab, und kein späteres überschreibt das Profil mit einem älteren Namen. Der Beitritt legt ihn ebenso an, falls er fehlt ([Beitritt](#beitritt)). Eine gelöschte erste Liste kommt nie wieder, weil der persönliche Bereich bis zur Kontolöschung bleibt. Verworfen: Anlegen in `GET /v1/users/me` (die Anmeldung hinge am Abgleich), in der Transaktion der Kontoanlage, per Backfill-Migration, Anlegen der Liste durch die App (zwei Geräte, zwei Listen). |
| Anzeigename bestehender Konten in `UserTelemetryMiddleware` statt per Migration | Eine Migration schriebe Mitgliedseinträge ohne neue Version und könnte den Datensatz `accountProfile` nicht über den Kern schreiben, Geräte sähen die Namen nie. Die Middleware erreicht jedes Konto ohne Namen bei seiner nächsten Anfrage, die Übernahme in die Einträge läuft über Einheiten des Kerns mit neuer Version. Verworfen: Vergabe erst im Abgleich (`GET /v1/users/me` und andere Endpunkte kennten bis dahin keinen Namen). |
| Profil des Kontos im ersten Abgleich vom Kern selbst, nicht als Beitrag zum ersten Abgleich | Die Kommandos der Beiträge entstehen vor der Transaktion, ihnen fehlte ein Name, den `UserTelemetryMiddleware` erst in derselben Anfrage vergibt. Der Kern liest den Namen deshalb nach dem Anlegen des persönlichen Bereichs mit einer eigenen Anweisung. Konten mit bestehendem persönlichem Bereich bekommen das Profil mit der Vergabe ihres Namens. Verworfen: ein `ISyncAccountBootstrapContributor` für das Profil (kennt den Namen nicht und erreicht bestehende Konten nie). |
| Mitgliedseintrag zwischen Datensatz und Konto | Datensätze nennen Personen über die Mitglieds-ID, nur der Server kennt das Konto dahinter. Beim Verlassen, Entfernen und bei der Kontolöschung ändert sich so eine Zeile je Bereich statt jedes Datensatzes, und kein Mitglied sieht die Konto-ID eines anderen, die über alle Bereiche hinweg gleich wäre. Verworfen: Konto-ID am Datensatz. |
| Eigene Bereiche je Konto unter der Sperre des persönlichen Bereichs gezählt | Zwei gleichzeitige Anlagen überschreiten die Grenze nicht gemeinsam, und Sperren laufen immer in derselben Reihenfolge: erst der persönliche Bereich, dann genau ein weiterer. Verworfen: erst den Zielbereich sperren und den persönlichen nur bei Bedarf. |
| „Vom eigenen Konto entfernt“ aus den angewendeten Löschungen des Wurzel-Datensatzes | Der Kern speichert jedes Kommando samt Ziel und Ergebnis ohnehin, ein partieller Index findet die Löschungen eines Kontos; damit das Kennzeichen nicht mit der Aufbewahrung verfällt, nimmt das Aufräumen diese Löschungen aus (siehe unten). Verworfen: eine eigene Tabelle gelöschter Bereiche. |
| Steuer-App der Simulationsumgebung als eigene Web-App im Testcode | Beide Instanzen bleiben Byte für Byte die Pipeline der API, und Uhr, Tokens, Aufräum-Lauf und Zurücksetzen brauchen in der API keinen Code, den nur Tests aufrufen; den Aufräum-Lauf startet die Steuer-App über den öffentlichen `SyncCleanupRunner`, den in Produktion `SyncCleanupService` aufruft ([#137](https://github.com/Murmli/MurmliV2/issues/137)). Verworfen: Steuer-Endpunkte nach `UseApi()` auf einer der Instanzen (die Instanzen unterschieden sich). |
| Server als Schreiber über dieselbe Einheit wie Kommandos der Geräte | Änderungen des Servers bekommen Claim, Konfliktregeln, Version und Löschmarkierung ohne zweiten Weg, Geräte erfahren sie wie jede andere. `System` speichert die Kommando-ID beim Besitzer des Bereichs, so verschwindet sie mit dessen Konto ([#130](https://github.com/Murmli/MurmliV2/issues/130)). Kommandos des Servers, die schon vor der Verarbeitung als ungültig auffallen, speichert der Kern nicht: Sie sind Fehler im Code und bei jeder Wiederholung gleich (ein `invalid` erst in der Verarbeitung, etwa aus Schritt 7, speichert er wie bei einem Gerät). Einen Wurzel-Datensatz löscht auch der Server nur im Namen des Besitzers: `removedByOwnAccount` stammt aus den gespeicherten Löschungen des Kontos, ein Löschen als `System` oder im Namen eines Mitglieds meldete es sonst dauerhaft dem falschen Konto. Verworfen: Änderungen per eigenem SQL (Geräte erführen sie nie). |
| Tokens der Simulation von der Steuer-App, `iat` aus der Uhr des Servers | Die Simulation braucht weder JWT-Code noch den Schlüssel. `iat` muss der gestellten Uhr folgen, weil der Löschvermerk die Uhr des Servers trägt und mit `iat` verglichen wird ([authentication.md](authentication.md)); mit `iat` aus der Echtzeit legte nach einer Kontolöschung bei zurückgestellter Uhr schon ein älteres Token das Konto wieder an, bei vorgestellter Uhr dagegen kein neues. Verworfen: den Schlüssel an die Simulation geben. |
| Simulationsumgebung als expliziter Test im Testprojekt | Gestellte Uhr, freie Ports, kein `auth` und zwei Instanzen an einer Datenbank, gestartet mit einem Befehl. Verworfen: Ressourcen des AppHost im Run-Mode (Systemuhr, feste Ports, warten auf `auth`, Replikate hinter einem Proxy). |
| Austritte in `sync.departures` statt eines Kennzeichens in `sync.processed_commands` | `removedByOwnAccount` muss ein Verlassen über das Löschen des Bereichs durch den Besitzer hinaus melden und mit einem erneuten Beitritt verlieren. Die Zeile (Konto, Bereich) ohne Fremdschlüssel auf den Bereich überlebt ihn, und der Beitritt löscht sie, ohne die gespeicherte Vorgangs-ID des Verlassens anzufassen. Verworfen: das Verlassen aus `sync.processed_commands` lesen (ein Beitritt könnte es nicht aufheben, ohne die Wiederholung des Verlassens zu brechen, und eine Reihenfolge über Zeitpunkte ist bei derselben gestellten Uhr in Tests nicht eindeutig). |
| Ein offenes Angebot des Besitzes belegt einen Platz der Grenze fremder Bereiche des Besitzers | Mit der Annahme wird der bisherige Besitzer Mitglied, ohne dass die Einheit seinen persönlichen Bereich sperrt; weil sein Angebot den Platz schon belegt, bleibt die Summe gleich und die Grenze auch über wiederholte Wechsel genau. Verworfen: eine weiche Grenze (fremde Bereiche wüchsen mit jedem Wechsel über die Grenze), beim Annehmen zusätzlich den persönlichen Bereich des bisherigen Besitzers sperren (eine zweite persönliche Sperre gegen die feste Reihenfolge, und der Empfänger bekäme eine Ablehnung, die nur der Besitzer beheben kann). |
| Angebote des Besitzes ohne Ablauf, ein neues ersetzt das offene | Ein Angebot endet durch Zurückziehen, Ablehnen, ein Angebot an ein anderes Mitglied oder das Ende der Mitgliedschaft des Empfängers. Verworfen: ein Ablauf (bräuchte einen Schritt im Aufräumen und ein Feld im Vertrag). |
| Jeder Verweis eines Datensatzes hält einen ehemaligen Mitgliedseintrag, auch `createdBy` | Der Fremdschlüssel ohne Löschweitergabe verlangt es ohnehin (sonst scheitert das Löschen mit 23503), und Export und Entfernen der Datensätze einer Person brauchen den Eintrag. Folge: Wer je einen Artikel angelegt hat, bleibt allen Mitgliedern mit seinem letzten Namen sichtbar. Ehemalige Einträge ohne Verweis löscht der Vorgang sofort. Verworfen: nur Felder zählen, die an Geräte gehen. |
| Untergrenze und Löschen der Löschmarkierungen in einer Transaktion je Bereich | Bricht das Aufräumen an beliebiger Stelle ab, gilt je Bereich beides oder keins, und kein Gerät bekommt eine Antwort, in der eine Löschung fehlt ([#132](https://github.com/Murmli/MurmliV2/issues/132)). Eine Transaktion je Bereich hält die Sperre kurz, wie bei jedem Vorgang über mehrere Bereiche. Verworfen: erst nach Zeit löschen und die Untergrenze danach anheben. |
| Kommando-IDs nach `LEAST(time, processed_at)` plus Sicherheitsabstand aufräumen | Ein erneut gesendetes Kommando wirkt nie doppelt: Ist die ID eines übernommenen Kommandos entfernt, ist es ohnehin `tooOld`, auch wenn die Uhr des Geräts bis zur Toleranz vorging; ein abgelehntes oder ignoriertes hatte keine Wirkung und wird neu geprüft. IDs von Kommandos weit in der Zukunft bleiben nicht bis zu deren Zeitpunkt. Verworfen: nur nach `time` (solche IDs blieben bis dahin), nur nach `processed_at` (ein Fenster bis zur Toleranz der Uhr, in dem ein Kommando doppelt wirken könnte). |
| Löschmarkierungen und Kommando-IDs vor den Beiträgen, an der Zeitgrenze `SyncCleanupStopped` statt `SyncCleanupCompleted` | Die Schritte des Kerns sind Anweisungen über Portionen ohne Aufrufe anderer Dienste; ein Beitrag kann mit vielen einzelnen Schreibvorgängen oder Aufrufen anderer Dienste die ganze Zeitgrenze aufbrauchen, und die Schritte des Kerns liefen dann in keinem Lauf mehr. Ein Lauf, der an seiner Zeitgrenze endet, meldet das als Warning (`SyncCleanupStopped`, in `murmli.sync.cleanup.runs` als `stopped`, ohne neue `last_success_time`) statt als Abschluss, damit der Alarm auf ausbleibende erfolgreiche Läufe ([telemetry.md](telemetry.md#abgleich)) einen Rückstand zeigt, den kein Lauf mehr schafft. Verworfen: Beiträge zuerst mit einem festen Anteil der Zeitgrenze (eine zweite Grenze ohne Grundlage für ihren Wert, die Schritte des Kerns begännen weiter erst danach). |
| Angewendete Löschungen eines Wurzel-Datensatzes bleiben in `sync.processed_commands` bis zur Löschung des Kontos | `removedByOwnAccount` verfällt so nie: Auch ein Gerät, das länger als die Aufbewahrung keinen Abgleich hatte, legt für einen Bereich, den das eigene Konto gelöscht hat, keinen Hinweis ab, wie [#122](https://github.com/Murmli/MurmliV2/issues/122) und [#124](https://github.com/Murmli/MurmliV2/issues/124) es zusagen. Kosten: eine Zeile je gelöschtem geteiltem Bereich, und der Durchgang über die Kommando-IDs läuft auf `ix_processed_commands_retain_from` an diesen Zeilen vorbei. Verworfen: das Kennzeichen mit der Kommando-ID verfallen lassen (schwächte diese Zusage). |
| Kontolöschung: zuerst die Markierung unter der Sperre des persönlichen Bereichs, dann je eigenem Bereich eine Transaktion | Das Anlegen eines Wurzel-Datensatzes liest die Markierung nach derselben Sperre, so legt nach der Markierung kein Kommando mehr einen Bereich an, der danach niemandem gehört ([#130](https://github.com/Murmli/MurmliV2/issues/130)). Eine Transaktion je Bereich folgt der Regel für Vorgänge über mehrere Bereiche ([#123](https://github.com/Murmli/MurmliV2/issues/123)). Das Anlegen liest Markierung und Zahl eigener Bereiche in einer Anweisung, auch wenn der Bereich des Ziels schon besteht: Ein `create` auf einen vorhandenen Bereich ist selten, ein neuer Bereich kostet so keine Anweisung mehr. Verworfen: die Bereiche ohne vorherige Markierung löschen, alle eigenen Bereiche mit einer Anweisung. |
| Markierung auch in den Heads | Ein Schnappschuss zwischen Markierung und dem Löschen der Kontozeile meldete die schon gelöschten eigenen Bereiche sonst als entfernt, nicht vom eigenen Konto. Die Heads-Anweisung liest die Markierung mit einer Unterabfrage, ohne eigene Anweisung, und schon die Heads vor den Kommandos beenden die Anfrage, sodass für ein markiertes Konto kein Kommando mehr läuft. |
| Zeitplan und Lease des Aufräumens nach dem `TimeProvider`, seine Zeitgrenze in Echtzeit | Der Zeitplan lässt sich mit der gestellten Uhr prüfen, und das Ende der Lease ist ein gespeicherter Zeitpunkt wie jeder andere des Abgleichs; in Produktion sind beide Uhren dieselbe. Die Zeitgrenze schützt den Betrieb und folgt deshalb der Echtzeit wie Frist und Budget einer Anfrage. |
| Einzel-Datentyp mit der Bereichs-ID als ID, ohne `delete` | Legen zwei Geräte desselben Kontos den Datensatz ohne Netz an, treffen beide dieselbe ID: Das zweite `create` wirkt wie `setFields`, ein zweiter Datensatz entsteht nie. `delete` ist `invalid`, weil eine gelöschte ID nie wiederkommt; ein Zurücksetzen schreibt einen Standardwert. Verworfen: ein Beitrag zum ersten Abgleich (erreicht Konten mit bestehendem persönlichem Bereich nie), zufällige IDs mit Zusammenführen am Server (ein zweiter Weg neben den Konfliktregeln). |
| Datentypen, die nur der Server schreibt, ausdrücklich per `WrittenOnlyByServer()` | Jedes Kommando eines Geräts auf sie ist sichtbar `rejected` mit `invalid`, und der Start prüft, dass sie nur Felder des Servers deklarieren. Verworfen: „keine Gruppen“ als stilles Kennzeichen (ein Einzel-Datentyp ohne Gruppen beantwortet ein `create {}` eines Geräts mit `ignored` und `lostToNewer`, das Kommando verschwände still, und der Start könnte eine vergessene Gruppe nicht mehr von Absicht unterscheiden). |
| Gruppen, die ein `create` nicht sendet, mit der Unix-Epoche als Zeitpunkt | Legen zwei Geräte desselben Kontos einen Einzel-Datensatz ohne Netz mit verschiedenen Gruppen an, hinge das Ergebnis sonst von der Reihenfolge der Ankunft ab: Das zuerst angekommene `create` gäbe auch den Gruppen, die es nicht sendet, seine Zeit, und eine ältere gesendete Gruppe des zweiten verlöre gegen einen bloßen Standard ([#195](https://github.com/Murmli/MurmliV2/issues/195)). Gilt für jeden Datentyp; die App sendet bei `create` bisher alle Gruppen, ihr Verhalten ändert sich nicht. Verworfen: nur für Einzel-Datentypen (zwei Regeln für dasselbe Kommando), Zeitpunkte nullbar machen (jede Tabelle und jeder Vergleich bräuchte einen Sonderfall). |
| Liste von Schlüsseln als ein Feld (`KeyList`) | Eine Reihenfolge gewinnt als Ganzes nach der späteren Zeit, wie jede Feldgruppe, und Geräte lesen sie ohne Zusammenführen. Verworfen: ein Datensatz je Schlüssel mit Position (Positionen zweier Geräte vermischten sich zu einer Reihenfolge, die niemand gewählt hat), ein JSON-Text (der Server prüfte die Schlüssel nicht). |
| Katalog der Einkaufsliste als Datei in `src/sync-cases/shopping/` und als `ShoppingCatalog` im Code | App und Server lesen dieselben Schlüssel ohne Paket, ein Test prüft, dass der Server jeden Schlüssel der Datei annimmt. Schlüssel in camelCase sind in Daten lesbar. Verworfen: Zahlen als IDs, eine Reihenfolge im Katalog (sie gilt je Person, [#86](https://github.com/Murmli/MurmliV2/issues/86)). |
| Reihenfolge der Kategorien als eine Liste je Konto, die als Ganzes gewinnt, unbekannte Kategorien am Server `invalid` | Entscheidung des Nutzers: eine Reihenfolge für alle Listen und Geräte eines Kontos, die zuletzt gewählte gilt. Fehlende Kategorien ergänzen Geräte an ihrer Standardposition, so braucht eine neue Kategorie keine Änderung gespeicherter Reihenfolgen. Unbekannte Kategorien lehnt der Server ab wie jeden unbekannten Schlüssel, weil das Backend immer vor der App ausgeliefert wird, die eine neue sendet. Verworfen: eine Reihenfolge je Liste (sie gilt je Person, 123a), unbekannte Schlüssel am Server speichern (der Katalog prüfte nichts mehr). |
| Einstellungen des Kontos als ein Einzel-Datensatz mit einer Gruppe je Einstellung, nicht gesetzt als `null` | Entscheidung des Nutzers: Jede Einstellung gewinnt für sich, weitere kommen als neue Gruppen ohne neuen Datentyp dazu. `null` unterscheidet „im Konto noch nicht gesetzt“ von einem gewählten Wert, darauf beruht, dass ein Konto ohne Wert den des ersten Geräts übernimmt ([#195](https://github.com/Murmli/MurmliV2/issues/195)). Verworfen: ein Datentyp je Einstellung (je Einstellung Tabelle, Migration und Anbindung in der App), ein Datensatz je Einstellung mit Schlüssel und Wert (der Server prüfte die Werte nicht je Einstellung), Standardwerte statt `null` (ein Konto ohne Wert sähe aus wie eines mit dem Standard). |
| Gleichzeitige erste Abgleiche zweier Geräte eines Kontos ohne Wert: der neuere Wert gewinnt | Schreiben zwei Geräte desselben Kontos ohne Wert ihre Einstellungen gleichzeitig zum ersten Mal, gilt wie sonst die spätere Zeit je Einstellung, auch wenn das ältere Gerät „aus“ für Fehlerberichte schrieb und das neuere „an“. Das abgeschaltete Gerät übernimmt dann „an“ aus dem Konto. Entscheidung des Nutzers: hingenommen, weil der Fall eng ist (beide Geräte zugleich zum ersten Mal, das Konto ohne Wert). Verworfen: eine Regel am Server, nach der „aus“ gewinnt (sie träfe auch spätere bewusste Änderungen auf „an“). |
| Sprache und Fehlerberichte liest die App aus den Einstellungen des Geräts, der Datensatz des Kontos gleicht sie nur ab | Beide gelten schon vor der Anmeldung und ohne Netz (Fehlerberichte ab dem Start der App), und das Gerät behält nach Abmelden und Kontolöschung die zuletzt gültigen Werte, obwohl das Abmelden alle Tabellen leert ([#195](https://github.com/Murmli/MurmliV2/issues/195)). Verworfen: den Datensatz als einzige Quelle lesen (vor dem ersten Abgleich und nach dem Abmelden gäbe es keinen Wert). |
| Übernahme der Werte des Geräts über eine lokale Marke in `account_settings_reconciliations` | Die Marke verschwindet mit dem Leeren beim Abmelden, so läuft die Übernahme genau einmal je Anmeldung, und Kommandos und Marke stehen in einer Transaktion. Verworfen: ein Haken im Kern für den ersten Abgleich (der Kern kennte eine Regel eines Datentyps), ein Eintrag in den SharedPreferences (überdauerte das Abmelden und läge nicht in derselben Transaktion). |
| Beim Upgrade auf Version 5 der lokalen Datenbank wartet die App auf einen neuen ersten Abgleich | Der Step setzt `first_sync_completed` zurück. Sonst liefe die Übernahme vor dem vollständigen Stand mit dem neuen Datentyp: Das Gerät hielte das Konto für eines ohne Werte und überschriebe mit seinem neueren `create` Werte, die andere Geräte schon geschrieben haben. Bis zum nächsten Abgleich nimmt die App keine Kommandos an. |
| „Aus“ gewinnt für Fehlerberichte nur bei der Übernahme nach einer Anmeldung | Ein Gerät, auf dem der Nutzer vor der Anmeldung abgeschaltet hat, wird nie still wieder eingeschaltet ([#195](https://github.com/Murmli/MurmliV2/issues/195)). Es zählt nur eine gespeicherte Wahl, ein Gerät ohne Wahl übernimmt den Wert des Kontos ([#271](https://github.com/Murmli/MurmliV2/issues/271)). Verworfen: den Standard „aus“ wie eine Wahl behandeln (jede Anmeldung auf einem neuen Gerät schaltete die Fehlerberichte auf allen Geräten des Kontos ab). Danach gilt wie bei jeder Einstellung die spätere Änderung, sonst ließe sich der Schalter auf keinem Gerät wieder einschalten. |
| Abgehakte Artikel nach der Ankunft am Server entfernen, mit Bedingung unter der Sperre der Liste | Ein Gerät mit weit nachgehender Uhr ließe einen Artikel sonst sofort verschwinden ([#141](https://github.com/Murmli/MurmliV2/issues/141)). Die Bedingung lässt ein Herausnehmen des Hakens gewinnen, das zwischen Abfrage und Löschen ankommt. Verworfen: die Gerätezeit des Abhakens, Löschen per eigenem SQL (Geräte erführen es nie). |
| Lasttests gegen die veröffentlichte API in einem Container mit den Grenzen der kleinsten Instanz | CPU und Speicher wie in Azure, gemessen von außen, ohne das Kontingent des Containers anzutasten ([#137](https://github.com/Murmli/MurmliV2/issues/137)); der Build läuft per `dotnet publish` und wird in das Image von ASP.NET Core eingebunden. Verworfen: Dockerfile oder `PublishContainer` (ein Image-Build je Lauf), Messen an `ApiHost` im Testprozess (keine Grenzen für CPU und Speicher, Testcode und API teilten sich die Maschine). |
| Modelle des Protokolls in der App von Hand mit dart_mappable, ohne erzeugten API-Client | Der Kern braucht nur einen Endpunkt und liest Rahmen, Vorgaben und Datensätze unterschiedlich streng. `StrictJsonType` an den Feldern des Rahmens, weil dart_mappable unpassende einfache Werte still umwandelt. Verworfen: ein mit swagger_parser erzeugter Client samt `v1.json` (im Prototyp; dessen Modelle verlangten jede Vorgabe und mussten umgangen werden). |
| Zeiten der Hinweise nach der Uhr des Geräts, ohne Korrektur | Hinweise verlassen das Gerät nie, angezeigt und nach 30 Tagen entfernt werden sie mit derselben Uhr. Verworfen: die korrigierte Uhr der Kommandos (Zeiten sprängen mit jeder neuen Abweichung). |
| Lasttests: Anfragen ohne Pause, Verbrauch nur an den Rändern eines Messfensters, ohne geplanten Aufräum-Lauf | Vergleichbar sind die CPU-Millisekunden je Anfrage oder Kommando, unabhängig vom Takt. Dass 512 MiB reichen, belegt die Prüfung auf `OOMKilled`; einen Spitzenwert des Speichers misst der Lauf nicht. Der Aufräum-Lauf fiele zu beliebiger Zeit in ein Messfenster. Verworfen: Pausen zwischen den Anfragen (eine Stellschraube ohne Grundlage, die Dauern hingen von ihr ab), Stats von Docker während des Fensters lesen ([#137](https://github.com/Murmli/MurmliV2/issues/137) liest nur an den Rändern). |
