# Telemetrie

`Murmli.Backend.Telemetry` (`AddTelemetry()`) richtet OpenTelemetry für die .NET-Hosts `api` und `product-import` ein, `auth` hat ein eigenes Setup (siehe [`auth`](#auth)).

## Was aufgezeichnet wird

Quellen und Meter stehen in `AddTelemetry()`, die von `Npgsql` registrieren die Aspire-Integrationen selbst. Npgsql-Spans enthalten nie Parameterwerte.

Die Ids eigener Logs stehen je Projekt in `Diagnostics/LogEvents.cs`, jedes hat seinen Block: ab 1000 `Murmli.Backend.ProductImport`, ab 2000 `Murmli.Backend.Api`, ab 3000 `Murmli.Backend.Sync`, ab 4000 `Murmli.Backend.Billing`, ab 5000 `Murmli.Backend.Ai`.

### Konto-Id

`UserTelemetryMiddleware` läuft nach Authentifizierung und Autorisierung ([api.md](api.md#pipeline)), sucht zu `sub` die eigene Id in `identity.users` (schreibt höchstens einmal am Tag den Tag der letzten Anfrage und vergibt einem Konto ohne Anzeigenamen einen, [authentication.md](authentication.md#datenmodell)) und setzt sie, wenn es ein Konto gibt, als `UserId` am Request-Span und als Log-Scope für den Rest der Anfrage, schon vor dem Schreiben des Tags der letzten Anfrage (auch an EF-Core-Command-Logs, an `DatabaseUnavailable` und `AccountResolutionFailed` dieses Schreibens und der Vergabe des Namens sowie an `UnhandledException`). Suche in Application Insights:

```kusto
union requests, traces, exceptions
| where tostring(customDimensions.UserId) == "<Konto-Id>"
```

Ohne `UserId` bleiben:

- Anfragen ohne Anmeldung oder ohne Konto (nie `GET /v1/users/me` aufgerufen, Konto gelöscht), der Produktimport und `auth`.
- Der erste `GET /v1/users/me`, der das Konto anlegt: nur der Log `UserCreated` trägt die Id.
- `GET /app-version` und Anfragen, die `AppVersionMiddleware` ablehnt, beide enden vor der `UserTelemetryMiddleware`, sowie der Log 2018 ([Mindestversion der App](#mindestversion-der-app)).
- Kind-Spans (Npgsql, HttpClient), sie hängen über die Trace-ID am Request.
- Logs vor der Middleware (Authentifizierung) und die der Abfrage der Konto-Id samt `DatabaseUnavailable` oder `AccountResolutionFailed`, wenn sie scheitert.
- Der Aufräum-Lauf des Abgleichs samt seinem Span `sync cleanup run`, er läuft ohne Anfrage. Ausgenommen ist das Abschließen hängengebliebener Kontolöschungen: Es loggt je Konto mit `UserId` als Log-Scope ([authentication.md](authentication.md#konto-löschen)).
- Das Mithören des Abgleichs (`LiveListener`) mit seinen Logs 2007 bis 2010, es läuft ohne Anfrage ([Live-Kanal](#live-kanal)).
- Das Bereinigen der Einkaufsliste mit seinem Span und seinen Logs 2011 und ab 5000 (nicht 5017), es läuft ohne Anfrage ([KI](#ki)).
- Die Verarbeitung der Ereignisse von RevenueCat und der Abgleich mit RevenueCat, sie laufen ohne Anfrage. Ihre Logs 4002 und 4007 tragen die Konto-Id als eigene Property ([Abo und Credits](#abo-und-credits)).
- Das Neuschreiben des Kontostatus nach einer Marke mit seinem Log 2013 und die Auflösung einer Abo-Teilung nach dem Ende des Abos (2017), beides läuft ohne Anfrage ([Abo und Credits](#abo-und-credits)).
- Der Log 4005, auch innerhalb einer Anfrage und dann auch ohne deren Trace-ID ([Abo und Credits](#abo-und-credits)).
- Metriken, ihre Tags tragen nie Ids.

### Abgleich

Der Kern zeichnet über `SyncTelemetry` auf (Meter und `ActivitySource` `Murmli.Backend.Sync`, den Meter aus `IMeterFactory`), die API zählt abgewiesene Anfragen, die Verbindungen und Anstöße des Live-Kanals und das Mithören über `ApiTelemetry` (Meter `Murmli.Backend.Api`). Instrumente und Tags heißen im Stil von OpenTelemetry (`murmli.sync.*`), Span-Attribute und Log-Properties in PascalCase aus `LogProperties` wie `UserId`. Werte von Tags stammen nur aus festen Mengen des Servers: Status, Gründe und Ursachen aus [sync.md](sync.md#ergebnisse) unverändert (`none`, wenn ein Ergebnis keins von beiden hat), Kommandoart und Datentyp nur, wenn der Server sie kennt, sonst `unknown`.

| Instrument | Art, Einheit | Tags | Aufgezeichnet |
| --- | --- | --- | --- |
| `murmli.sync.commands` | Counter `{command}` | `murmli.sync.command.status`, `murmli.sync.command.reason`, `murmli.sync.command.kind`, `murmli.sync.data_type`, `murmli.sync.writer` (`device` oder `server`) | je Ergebnis eines Kommandos eines Geräts oder des Servers als Schreiber, auch `alreadyProcessed` (Grund `none`) und `failed`; nicht Kommandos ohne Ergebnis, nicht die der Beiträge zum ersten Abgleich und nicht die des Profils des Kontos (`accountProfile`) und des Kontostatus (`accountStatus`) |
| `murmli.sync.request.commands` | Histogram `{command}` | – | je Anfrage, die der Kern verarbeitet: Zahl ihrer Kommandos, auch 0 |
| `murmli.sync.device.pending_commands` | Histogram `{command}` | – | `pendingCommandCount` der Anfrage, wenn vorhanden und nicht negativ |
| `murmli.sync.device.oldest_pending_age` | Histogram `s` | – | `oldestPendingCommandAgeSeconds` der Anfrage, ebenso |
| `murmli.sync.response.size` | Histogram `By` | `murmli.sync.response.compressed` | je Antwort mit 200: Größe des JSON vor gzip |
| `murmli.sync.response.compressed_size` | Histogram `By` | – | je Antwort mit gzip: gesendete Größe |
| `murmli.sync.full_state.scopes` | Counter `{scope}` | `murmli.sync.full_state.reason` (Tabelle unten) | je Bereich mit vollständigem Stand |
| `murmli.sync.scopes.removed` | Counter `{scope}` | `murmli.sync.removed_by_own_account` | je Bereich in `removedScopes` |
| `murmli.sync.requests.rejected` | Counter `{request}` | `murmli.sync.rejection.reason`: `account_gone` (410), `invalid_request` (400, 415 ohne `Content-Type`), `request_too_large` (413), `rate_limited_device`, `rate_limited_account`, `rate_limited_commands` (429), `service_unavailable` (503) | je Anfrage, die `/v1/sync` selbst abweist; nicht die 401 und 403 der Anmeldung, die 415 des Routings und die 503 der `UserTelemetryMiddleware` (Log `DatabaseUnavailable`) |
| `murmli.sync.live.connections.opened` | Counter `{connection}` | – | je Verbindung des [Live-Kanals](#live-kanal), deren Strom beginnt |
| `murmli.sync.live.connections.ended` | Counter `{connection}` | `murmli.sync.live.end.reason`: `device_closed` (das Gerät hat abgebrochen), `max_duration`, `replaced` (dasselbe Gerät hat neu verbunden), `shutdown` (die Instanz fährt herunter), `account_deleted` (die Löschung des Kontos hat begonnen, Meldung `gone`), `error` (Schreiben gescheitert, ohne Abbruch des Geräts) | je beendeter Verbindung |
| `murmli.sync.live.connections.rejected` | Counter `{connection}` | `murmli.sync.live.rejection.reason`: `account_gone` (410), `invalid_request` (400), `rate_limited` (429, Verbindungsaufbau je Gerät), `connection_limit` (429, Höchstzahl je Konto) | je Verbindung, die `GET /v1/sync/live` selbst abweist; nicht die 401 und 403 der Anmeldung und die 503 der `UserTelemetryMiddleware` |
| `murmli.sync.live.connections.active` | ObservableGauge `{connection}` | – | offene Verbindungen dieser Instanz, nur im Speicher |
| `murmli.sync.live.nudges.sent` | Counter `{nudge}` | – | je `changed`, das ein Strom geschrieben hat |
| `murmli.sync.live.nudges.coalesced` | Counter `{nudge}` | – | je Anstoß, der in einem schon wartenden aufgeht, während der Strom nicht schreibt |
| `murmli.sync.live.nudges.dropped` | Counter `{nudge}` | – | ebenso, während der Strom gerade schreibt (eine langsame Verbindung) |
| `murmli.sync.live.listener.connected` | ObservableGauge `{connection}` | – | 1, solange das Mithören dieser Instanz mithört, sonst 0 (auch vor dem ersten `LISTEN`), nur im Speicher |
| `murmli.sync.live.listener.restarts` | Counter `{restart}` | – | je Verlust der Verbindung des Mithörens: Abbruch, gescheitertes Öffnen oder `LISTEN`, ausgebliebene Selbstprüfung; je gescheitertem Versuch einer |
| `murmli.sync.live.listener.outage.duration` | Histogram `s` | – | je Wiederverbinden: Zeit vom ersten Verlust bis zum erfolgreichen `LISTEN`, nicht beim ersten Start ohne Fehlschlag |
| `murmli.sync.live.listener.self_checks` | Counter `{check}` | `murmli.sync.live.self_check.result`: `succeeded`, `missed` | je Selbstprüfung des Mithörens |
| `murmli.sync.cleanup.runs` | Counter `{run}` | `murmli.sync.cleanup.result`: `succeeded` (auch wenn ein Beitrag mit einer Exception scheitert, die keine Störung der Datenbank ist), `stopped` (an der Zeitgrenze), `failed`, `skipped` | je Aufräum-Lauf |
| `murmli.sync.cleanup.duration` | Histogram `s` | – | je Lauf außer `skipped` |
| `murmli.sync.cleanup.removed` | Counter `{row}` | `murmli.sync.cleanup.kind`: `tombstones`, `processed_commands`, `former_member_entries`, `invitations` und der `Name` jedes Beitrags | je Lauf außer `skipped`, auch mit 0: `tombstones`, `processed_commands`, `former_member_entries` und `invitations` immer, jeder Beitrag, den der Lauf startet, mit dem, was er über `SyncCleanupContext.AddRemovedRecords` gemeldet hat – läuft er durch, alles, wirft er (auch mit einer Störung der Datenbank) oder bricht ihn die Zeitgrenze oder der Aufrufer ab, alles bis dahin; Beiträge, die der Lauf nicht mehr startet, fehlen; `stale_account_deletions` zählt immer 0, abgeschlossene Kontolöschungen zeigt `StaleAccountDeletionCompleted` (2004), wegen einer Sperre aufgeschobene `StaleAccountDeletionDeferred` (2006) |
| `murmli.sync.cleanup.last_success_time` | ObservableGauge `s` | – | Uhr des letzten Laufs mit `succeeded` dieser Instanz als Unix-Sekunden (nicht `stopped`), nur im Speicher; ohne erfolgreichen Lauf kein Wert |

| `murmli.sync.full_state.reason` | Vollständiger Stand, weil ([sync.md](sync.md#vollständiger-stand-und-änderungen)) |
| --- | --- |
| `no_token` | die Anfrage kein Token hat |
| `unreadable_token` | das Token nicht lesbar ist |
| `database_identity` | die Kennung der Datenbank im Token abweicht |
| `root_delete_not_applied` | ein `delete` des Wurzel-Datensatzes in dieser Anfrage nicht angewendet wurde |
| `unknown_scope` | das Token den Bereich nicht nennt |
| `epoch` | die Epoche abweicht |
| `below_floor` | die Version im Token unter der Untergrenze liegt |
| `ahead_of_server` | die Version im Token über der des Servers liegt |
| `too_many_deletions` | über der Version im Token mehr Löschmarkierungen liegen als die Schwelle |

Treffen mehrere Gründe zu, zählt der erste der Tabelle.

Ohne eigenen Code kommen die Dauer der Anfragen (`http.server.request.duration`, in Application Insights die Tabelle `requests` mit `POST /v1/sync`) und die Pool-Metriken von Npgsql (`db.client.connection.count` mit `db.client.connection.state`, `db.client.connection.max`, `db.client.connection.npgsql.pending_requests`, `db.client.connection.npgsql.timeouts`); ein eigenes Instrument für die Dauer gibt es nicht.

Am Request-Span von `POST /v1/sync` setzt der Kern `DeviceId`, `SyncCommandCount` und, wenn das Gerät sie schickt und sie nicht negativ sind, `SyncPendingCommandCount` und `SyncOldestPendingCommandAgeSeconds`; bei einer Antwort mit 200 zusätzlich `SyncProcessedCommandCount` (Kommandos mit Ergebnis), `SyncFullStateScopeCount`, `SyncRemovedScopeCount`, `SyncResponseBytes` (JSON vor gzip) und `SyncCompressed`. Kind-Spans je Phase gibt es nicht, die Zeiten der Datenbank zeigen die Npgsql-Spans. Application Insights speichert von Histogrammen nur Summe, Anzahl, Minimum und Maximum; Perzentile des Rückstands der Geräte kommen deshalb aus den Span-Attributen:

```kusto
requests
| where name == "POST /v1/sync"
| summarize percentile(toint(customDimensions["SyncPendingCommandCount"]), 95), percentile(toint(customDimensions["SyncOldestPendingCommandAgeSeconds"]), 95) by bin(timestamp, 1h)
```

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 3000 | `SyncCommandRejected` | Information | `DeviceId`, `CommandId`, `DataType`, `CommandKind`, `ScopeId`, `RecordId`, `Reason` | je Ergebnis `rejected` eines Kommandos eines Geräts; ein gespeichertes Kommando nicht erneut als `alreadyProcessed`, eines, das der Server nicht speichert (ohne lesbare Pflichtfelder oder mit unbekannter Art oder unbekanntem Datentyp, [sync.md](sync.md#ergebnisse)), bei jeder Wiederholung erneut; Ids nur, soweit lesbar, `DataType` und `CommandKind` nur, wenn der Server sie kennt |
| 3001 | `SyncScopeRemoved` | Information | `DeviceId`, `ScopeId`, `RemovedByOwnAccount` | je Bereich in `removedScopes` einer Antwort, höchstens 100 je Antwort (`murmli.sync.scopes.removed` zählt alle) |
| 3002 | `SyncCommandFailed` | Error mit Exception | `DeviceId`, `CommandId`, `DataType`, `CommandKind` | ein einzelnes Kommando scheitert; beim Server als Schreiber ([sync.md](sync.md#server-als-schreiber)) ohne `DeviceId`; `DataType` und `CommandKind` nur, wenn der Server sie kennt |
| 3003 | `SyncDatabaseUnavailable` | Warning mit Exception | `Phase`: `bootstrap`, `accountStatus` (Vergleich und Neuschreiben des Kontostatus), `commands` oder `changes` | eine Störung der Datenbank beendet die Anfrage mit 503 |
| 3004 | `SyncAccountBootstrapped` | Information | `ScopeId` | der erste Abgleich eines Kontos, ein vorheriges `PUT /v1/users/me/display-name` oder ein vorheriger Beitritt (`POST /v1/invitations/join` oder `POST /v1/scopes/{scopeId}/shared-subscription-offer/accept`, [sync.md](sync.md#beitritt)) legt den persönlichen Bereich an ([sync.md](sync.md#erster-abgleich-eines-kontos)) |
| 3005 | `SyncCleanupCompleted` | Information | `DurationMilliseconds`, `RemovedTombstoneCount`, `RemovedProcessedCommandCount`, `RemovedRecordCount`, `RemovedMemberEntryCount` (ehemalige Mitgliedseinträge ohne Verweis), `RemovedInvitationCount`, `ReconciledMemberNameCount` (Mitgliedseinträge mit übernommenem Anzeigenamen, keine entfernten Zeilen, deshalb nicht in `murmli.sync.cleanup.removed`) | Ende eines vollständigen Aufräum-Laufs ([sync.md](sync.md#aufbewahrung-und-aufräumen)) |
| 3006 | `SyncCleanupSkipped` | Information | – | ein anderer Lauf hält die Lease |
| 3007 | `SyncCleanupFailed` | Error mit Exception | – | ein Beitrag oder der ganze Lauf scheitert, sein Aufrufer bricht ihn ab oder die Lease lässt sich nicht freigeben (dann auch nach `SyncCleanupCompleted` oder `SyncCleanupStopped`; die Lease läuft nach `Sync:Cleanup:LeaseDuration` ab) |
| 3008 | `SyncCleanupStopped` | Warning | `DurationMilliseconds`, `RemovedTombstoneCount`, `RemovedProcessedCommandCount`, `RemovedRecordCount`, `RemovedMemberEntryCount`, `RemovedInvitationCount`, `ReconciledMemberNameCount` | ein Aufräum-Lauf endet an seiner Zeitgrenze; den Rest erledigt der nächste Lauf |
| 3009 | `SyncInvitationCreated` | Information | `InvitationId`, `ScopeId` | der Besitzer eines Bereichs erzeugt eine Einladung ([sync.md](sync.md#mitgliedschaft)); nie mit Geheimnis, Hash oder Link |
| 3010 | `SyncInvitationUsed` | Information | `OperationKind` (`join` oder `preview`), `InvitationId` und `ScopeId` (soweit bekannt), `Status`, `Reason` | jedes Ergebnis eines Beitritts über eine Einladung im Kern (`SyncMembership`) außer der Antwort auf eine Wiederholung derselben Vorgangs-ID, bei der Vorschau nur Ablehnungen des Kerns ([sync.md](sync.md#beitritt)), nicht die Ablehnungen der API davor (Konto, Header, Rate-Limit, Body, unlesbares Geheimnis, [api.md](api.md#teilen)); nie mit Geheimnis, Hash oder Link |
| 3011 | `SyncMembershipOperationRejected` | Information | `OperationId`, `OperationKind` (`removeMember`, `leave`, `endSharing`, `offerOwnership`, `withdrawOwnershipOffer`, `acceptOwnershipOffer`, `declineOwnershipOffer`, `offerScopeToSharedSubscription` oder `joinByOffer`), `ScopeId`, `Reason` | jede Ablehnung von Mitglied entfernen, Verlassen, Teilen beenden, den Vorgängen am Besitz (anbieten, zurückziehen, annehmen, ablehnen) und dem Anbieten und Annehmen eines Bereichs in der [Abo-Teilung](billing.md#abo-teilung) im Kern (`SyncMembership`) außer der Antwort auf eine Wiederholung derselben Vorgangs-ID ([sync.md](sync.md#ende-einer-mitgliedschaft), [sync.md](sync.md#besitzwechsel)), nicht die Ablehnungen der API davor (Konto, Header, Rate-Limit, Body); angewendete Vorgänge loggt der Kern nicht |

Logs innerhalb einer Anfrage tragen `UserId` aus dem Scope der `UserTelemetryMiddleware`, der Kern setzt sie nie selbst; die Logs des Aufräum-Laufs sind ohne `UserId`, außer beim Abschließen hängengebliebener Kontolöschungen ([Konto-Id](#konto-id)). Übernommene Kommandos loggt der Server nicht einzeln, die Logs ergeben keinen Verlauf, wer wann was geändert hat ([#138](https://github.com/Murmli/MurmliV2/issues/138)).

Der Aufräum-Lauf öffnet den Span `sync cleanup run` (Quelle `Murmli.Backend.Sync`), unter dem die Npgsql-Spans des Laufs hängen; scheitert der Lauf (`failed`), steht sein Status auf `Error`, an der Zeitgrenze (`stopped`) bleibt er ungesetzt. Den Alarm „kein erfolgreicher Aufräum-Lauf seit 2 Tagen“ richtet ein Mensch für Produktion über `SyncCleanupCompleted` ein, das auch auffindbar ist, wenn gerade keine Instanz läuft; Läufe, die an ihrer Zeitgrenze enden (`SyncCleanupStopped`), zählen dafür nicht; Abfragen und Alarme gehören in die Betriebsdoku im BackOffice.

Was die App zum Abgleich loggt und an Sentry meldet, steht in [sync.md](sync.md#telemetrie-der-app); über die Trace-ID ihres Logeintrags bzw. den Support-Code findet sich der Request in `requests`.

Eigener Code schreibt nie Feldwerte, Anzeigenamen, das Token der Anmeldung, `sub`, das Token des Abgleichs, Geheimnisse und Links von Einladungen oder Bodys in Logs, Span-Attribute, Metrik-Tags oder Meldungen von Exceptions; Ids von Bereichen, Datensätzen, Kommandos, Geräten, Einladungen und Vorgängen nur in Logs und Span-Attribute. Das Geheimnis einer Einladung ist auch nie ein SQL-Parameter, der Kern bekommt nur seinen SHA-256 ([api.md](api.md#teilen)). Inhalte erscheinen nur unter `Telemetry:RecordSensitiveData` in den EF-Core-Command-Logs ([Sensible Daten](#sensible-daten)).

### Live-Kanal

Am Request-Span von `GET /v1/sync/live` setzt der Endpunkt `DeviceId`, sobald die Geräte-ID gültig ist. Der Request erscheint in Application Insights erst mit seinem Ende, mit der ganzen Dauer der Verbindung (bis rund 25 Minuten); Auswertungen und Alarme zur Dauer von Anfragen lassen ihn deshalb aus:

```kusto
requests
| where name != "GET /v1/sync/live"
```

Die Dauer in `http.server.request.duration` schaltet der Endpunkt ab (`DisableHttpMetrics`), offene Verbindungen zeigt `murmli.sync.live.connections.active`. Der Strom loggt nichts: Weder Beginn noch Ende noch ein Abbruch durch das Gerät erzeugen einen Log, die Zähler oben ersetzen sie.

Das Mithören ([sync.md](sync.md#mithören)) erzeugt keine Spans (`SuppressInstrumentationScope` um Öffnen, `LISTEN` und Selbstprüfung) und loggt ohne `UserId` ([Konto-Id](#konto-id)):

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 2007 | `LiveListenerStarted` | Information | – | das erste `LISTEN` einer Instanz ohne vorherigen Fehlschlag |
| 2008 | `LiveListenerReconnected` | Information | `OutageDurationMilliseconds` | jedes `LISTEN` nach einem Verlust, mit der Zeit seit dem ersten Verlust |
| 2009 | `LiveListenerConnectionLost` | Warning, mit Exception außer nach einer ausgebliebenen Selbstprüfung | – | je Verlust der Verbindung und je gescheitertem Versuch |
| 2010 | `LiveListenerSelfCheckMissed` | Warning | – | eine Selbstprüfung bleibt bis `Sync:Live:SelfCheckTimeout` aus, danach folgt `LiveListenerConnectionLost` |

Den Alarm „Mithören länger als 2 Minuten ohne Verbindung“ richtet ein Mensch für Produktion über `murmli.sync.live.listener.connected` und `LiveListenerConnectionLost` ohne folgendes `LiveListenerReconnected` ein; seine Definition gehört in die Betriebsdoku im BackOffice.

### Abo und Credits

Der Reader der Einstellungen ([billing.md](billing.md#ungültige-einträge)) loggt bei jedem Laden der Tabelle, also je Instanz höchstens etwa einmal je Haltedauer und Einstellung, nie einen Wert:

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 4000 | `BillingSettingInvalid` | Error | `SettingName` | der Eintrag einer bekannten Einstellung fehlt, lässt sich nicht lesen oder liegt außerhalb des erlaubten Bereichs, es gilt der Standard |
| 4001 | `BillingSettingWithoutDefault` | Error | `SettingName` | ein Eintrag gilt nicht, weil die Konfiguration keinen Standard für ihn nennt |

Eine Änderung im Admin-Bereich ([billing.md](billing.md#einen-wert-ändern)) hat keinen eigenen Log, sie steht samt Konto im [Protokoll](billing.md#protokoll) der Datenbank. Alte, neue und abgelehnte Werte stehen in keinem Log, keinem Span und keiner Metrik, nur als SQL-Parameter erscheinen sie unter `Telemetry:RecordSensitiveData` ([Sensible Daten](#sensible-daten)). `AdminSettingTelemetryTests` prüft das, auch für abgelehnte und gescheiterte Änderungen. Der Name der Einstellung steht im Pfad der Anfrage und so in ihrem Span (`url.path`), bei einer Einstellung je Produkt samt Produkt-Id: Neben der `UserId` sagt das nichts über ein Abo dieses Kontos, nur, dass es die Einstellung angesehen oder geändert hat. Legen zwei Änderungen gleichzeitig einen fehlenden Eintrag an, loggt EF Core die Unique Violation der zweiten als Error, ohne Werte; das ist erwartet und nicht unterdrückt.

Auch Kontosuche, [Abo](api.md#abo-eines-kontos), [Buchungen eines Kontos](api.md#buchungen-eines-kontos), [Korrekturen](billing.md#korrekturen) und das [gemeinsame Protokoll](api.md#gemeinsames-protokoll) im Admin-Bereich haben weder einen eigenen Log noch einen eigenen Span, eine gebuchte Korrektur zählt wie jede Buchung in `murmli.billing.bookings`. Suchbegriff, Anzeigename, Mengen, Begründung und was die Antworten über ein Abo nennen, stehen nur mit `Telemetry:RecordSensitiveData` und nur als SQL-Parameter in den EF-Core-Command-Logs ([Sensible Daten](#sensible-daten)), sonst nirgends, auch nicht nach einer abgelehnten Korrektur. Einzige Ausnahme ist das Produkt eines Abos ohne Kontingent im Log 4005, ohne das Konto. Suchbegriff, Konto-ID und der Cursor des Protokolls kommen im Body, die URL im Span der Anfrage nennt deshalb weder, wonach jemand sucht, noch, wessen Kontostand, Buchungen oder Abo er ansieht, wessen Kontostand er korrigiert oder wessen Änderungen er filtert ([api.md](api.md#entscheidungen)). Dass das angemeldete Konto korrigiert hat, zeigen Pfad und `UserId` wie bei jeder Anfrage. `AdminAccountTelemetryTests` prüft beides mit und ohne den Schalter.

Buchungen zum Kontostand ([billing.md](billing.md#kontostand)) zählt `BillingTelemetry` (Meter `Murmli.Backend.Billing`), eigene Logs haben sie nicht. Kontostand, Mengen, Art, Anlass, Art der Aktion und auslösendes Konto sowie die Begründung einer Korrektur und das Konto, das korrigiert hat, stehen in keinem Log, keinem Span-Attribut und keiner Meldung einer Exception; ihre SQL-Parameter erscheinen nur unter `Telemetry:RecordSensitiveData` ([Sensible Daten](#sensible-daten)). `CreditLedgerTelemetryTests` prüft beides, auch für `GET /v1/credits` samt Preis und `GET /v1/credits/bookings`. Der Cursor des Verlaufs steht bei der App als Teil der URL im Span seiner Anfrage (`url.query`): Er trägt nur Zeitpunkt und Id einer Buchung.

Was einer Gutschrift des Kontingents ([billing.md](billing.md#kontingent)) entgegensteht, loggt `SubscriptionRefresher` bei jedem Auslöser, bis ein Mensch es behebt oder der Zeitraum endet, nie mit einer Menge oder der Id des Abos:

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 4005 | `SubscriptionQuotaMissing` | Error | `SettingName` | ein bezahlter Zeitraum läuft, aber `Billing:Defaults` nennt für sein Produkt kein Kontingent; der Name enthält die Produkt-Id, das Konto steht deshalb nicht daneben, auch nicht über den Log-Scope oder die Trace-ID der Anfrage |
| 4006 | `QuotaGrantedToOtherAccount` | Error | `UserId` | das Kontingent des laufenden Zeitraums hat schon ein anderes Konto bekommen: entgegen der Annahme gehört ein laufendes Abo jetzt zu diesem Konto |

| Instrument | Art, Einheit | Tags | Aufgezeichnet |
| --- | --- | --- | --- |
| `murmli.billing.bookings` | Counter `{booking}` | `murmli.billing.booking.kind` (`startingCredits`, `quota`, `debit`, `reversal`, `correction` oder `expiry`), `murmli.billing.booking.origin` (`payer` für Abbuchung und Rückbuchung eines Auftrags, den ein Mitglied der [Abo-Teilung](billing.md#abo-teilung) ausgelöst hat, auch wenn dessen Konto gelöscht ist, sonst `own`) | je Buchung nach ihrem Commit, auch je beim Zugriff festgehaltenem Verfall; nicht für schon gebuchte Vorgänge und Abbuchungen ohne Deckung |

Aufrufe an RevenueCat ([billing.md](billing.md#anbindung-an-revenuecat)) erzeugen weder Spans noch Logs des `HttpClient` noch einen `traceparent`, denn ihr Pfad enthält die Konto-ID ([Entscheidungen](#entscheidungen)). Was dort schiefgeht, zeigen diese Logs, nie mit Inhalten einer Antwort oder eines Ereignisses:

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 4002 | `RevenueCatRequestFailed` | Warning, bei einer Ablehnung Error | `UserId`, `Reason` (Statuscode oder Art des Fehlers) | ein Aufruf scheitert; eine Ablehnung (etwa 401 oder ein falsches Projekt) behebt kein weiterer Versuch, sondern ein Mensch. `UserId` ist das Konto, dem der Aufruf gilt: bei der [Abfrage im Admin-Bereich](api.md#abo-eines-kontos) nicht das angemeldete, das nennt der Span der Anfrage. Ebenso bei 4006 |
| 4003 | `RevenueCatEventUnreadable` | Error | `EventRowId` (Id der Zeile in `billing.revenuecat_events`) | der Inhalt eines Ereignisses ist nicht lesbar |
| 4004 | `RevenueCatProcessingInterrupted` | Error mit Exception | – | die Verarbeitung im Hintergrund trifft bei einem Ereignis oder Konto auf eine unerwartete Exception, das Ereignis kommt später noch einmal an die Reihe, das Konto beim nächsten Durchgang |
| 4007 | `RevenueCatCustomerUnknown` | Warning | `UserId` | ein Ereignis nennt eine Konto-ID, die unbekannt ist oder deren Konto gerade gelöscht wird, und zu ihr gibt es keinen [Löschvermerk für RevenueCat](billing.md#löschvermerk-für-revenuecat): Das Ereignis löscht nichts. Der Kunde eines unbekannten Kontos bleibt bei RevenueCat, den eines Kontos, das gerade gelöscht wird, entfernt dessen Löschung. Der Log nennt weder Typ noch Inhalt des Ereignisses und keinen Abo-Stand |
| 2012 | `RevenueCatRunInterrupted` | Error mit Exception | – | eine Störung, meist der Datenbank, hat einen Durchgang des Diensts in der API beendet, er pausiert 1 Minute |

| Instrument | Art, Einheit | Tags | Aufgezeichnet |
| --- | --- | --- | --- |
| `murmli.billing.revenuecat.events.received` | Counter `{event}` | – | je gespeichertem Ereignis |
| `murmli.billing.revenuecat.events.processed` | Counter `{event}` | `murmli.billing.revenuecat.event.type` (Typ aus einer festen Liste, sonst `unknown`), `murmli.billing.revenuecat.event.outcome` (`processed`, `duplicate`, `deferred` oder `unreadable`) | je Versuch an einem Ereignis |
| `murmli.billing.revenuecat.event.delay` | Histogram `s` | – | je verarbeitetem Ereignis die Zeit vom Empfang bis zum Ende der Verarbeitung |
| `murmli.billing.revenuecat.failures` | Counter `{failure}` | `murmli.billing.revenuecat.failure.reason` (`rateLimited`, `locked`, `serverError`, `timeout`, `unreachable`, `unreadable` oder `rejected`) | je gescheitertem Aufruf |
| `murmli.billing.revenuecat.deviations` | Counter `{deviation}` | – | je Konto, dessen Abo-Stand der Abgleich ändert ([billing.md](billing.md#abgleich-mit-revenuecat)) |

Die Suche nach fälligen Ereignissen und die Übernahme des Durchgangs läuft ohne Spans und OpenTelemetry-Logs (`SuppressInstrumentationScope`), sonst schriebe jede unbeschäftigte Instanz alle 5 Sekunden welche.

Das Neuschreiben des [Kontostatus](billing.md#marke-für-den-kontostatus) nach einer Marke hat einen Log. Er nennt nie Kontostatus oder Grund, und die Suche nach Marken läuft ebenso ohne Spans und OpenTelemetry-Logs:

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 2013 | `AccountStatusInterrupted` | Error mit Exception | – | eine Störung, meist der Datenbank, hat die Suche nach Marken, das Prüfen der [Abo-Teilung](billing.md#abo-teilung) eines Zahlers oder das Neuschreiben für mindestens ein Konto verhindert (geloggt ist die erste), der Dienst in der API pausiert 1 Minute |

Die [Abo-Teilung](billing.md#abo-teilung) loggt nur Ids, nie Geheimnis, Hash, Link oder Namen und auch nicht, wer wie viel verbraucht hat (`SharedSubscriptionTelemetryTests` prüft das, auch für Spans und Metriken):

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 2014 | `SharedSubscriptionInvitationCreated` | Information | `InvitationId`, `SharedSubscriptionId` | ein Zahler erzeugt eine Einladung |
| 2015 | `SharedSubscriptionOperationCompleted` | Information | `OperationKind` (`requestSharedSubscriptionJoin`, `withdrawSharedSubscriptionJoin`, `approveSharedSubscriptionJoin`, `declineSharedSubscriptionJoin`, `removeSharedSubscriptionMember` oder `leaveSharedSubscription`), `InvitationId` (nur beim Anfragen; leer, wenn die Einladung unbekannt ist oder unter der Vorgangs-ID schon ein anderer Vorgang steht), `JoinId` (nur beim Zurückziehen, Freigeben und Ablehnen), `MemberId` (nur beim Entfernen), `Reason` (Schlüssel der Ablehnung, leer bei Erfolg) | ein Vorgang mit Vorgangs-ID endet, auch mit einer Ablehnung; nicht für eine Wiederholung und nicht für Ablehnungen vor dem Vorgang (Header, Body, Einwilligung, Geheimnis, Rate-Limit) |
| 2016 | `SharedSubscriptionJoinExpired` | Information | `JoinId` | der Aufräum-Lauf findet einen wartenden Beitritt nach seinem Ablauf; ein vorher durch eine neue Anfrage ersetzter fehlt |
| 2017 | `SharedSubscriptionDissolved` | Information | `SharedSubscriptionId`, `Reason` (`PayerLeft`: Der Zahler ist ausgetreten, `AccountDeleted`: Die Löschung seines Kontos hat begonnen, `SubscriptionEnded`: Sein Abo hat geendet) | eine Abo-Teilung ist aufgelöst; ihre wartenden Beitritte enden damit ohne eigenen Log |

Angebote von Listen haben keinen eigenen Log: Nur Ablehnungen beim Anbieten und Annehmen loggt der Kern als `SyncMembershipOperationRejected` ([Abgleich](#abgleich)).

### KI

Je Versuch an einem Auftrag öffnet `ItemRefinementRunner` ([ai.md](ai.md#bereinigen)) den Span `refineShoppingListItem` (Quelle `Murmli.Backend.Ai`) mit `ScopeId` und `RecordId`, ohne `UserId`. Unter ihm hängen die Npgsql-Spans, der HTTP-Aufruf und der Span des SDK (Quelle `com.anthropic.sdk.csharp`, in `AddTelemetry()` eingetragen) mit Modell, Tokens, Grund des Endes und Id der Anfrage beim Anbieter. Start samt Abbuchung und die Rückbuchung eines geänderten Eintrags laufen davor bzw. ohne ihn, ihre Npgsql-Spans hängen an keinem anderen. Suche und Übernahme laufen ohne Spans und OpenTelemetry-Logs (`SuppressInstrumentationScope`), sonst schriebe jede unbeschäftigte Instanz alle 5 Sekunden SQL-Logs.

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 5000 | `ItemRefinementAttemptFailed` | Warning | `ScopeId`, `RecordId`, `FailedAttemptCount` | je Fehlversuch, beim vierten gibt das Backend auf |
| 5001 | `ItemRefinementAttemptThrew` | Error | `ScopeId`, `RecordId`, `ExceptionType` | eine unerwartete Exception beim Aufruf, nur mit ihrem Typ, zählt als Fehlversuch |
| 5002 | `ItemRefinementCompleted` | Information | `ScopeId`, `RecordId`, `ArticleCount`, `Status` | ein Eintrag ist erledigt: `Status` ist das Ergebnis des ersten Schreibens, `ignored` heißt verworfen, ebenso `rejected` (die Liste ist gelöscht), 0 Artikel heißt unbrauchbar, aufgegeben, ohne Konto oder durch eine [Sperre der KI](ai.md#ki-eines-kontos-sperren) oder [des Kontos](authentication.md#konto-sperren) ausgeschlossen |
| 5003 | `RefinedArticleNotWritten` | Warning | `ScopeId`, `RecordId`, `Status`, `Reason` | der Kern übernimmt einen Artikel nicht |
| 5010 | `AiKeySkipped` | Warning | `KeyNumber` (Position, ab 1), `StatusCode`, `RequestId` | ein Schlüssel ist abgelehnt oder erschöpft und pausiert |
| 5011 | `AiKeysUnavailable` | Error | `KeyCount` | kein Schlüssel ist nutzbar |
| 5012 | `AiCallRejected` | Warning | `StatusCode`, `ErrorType`, `ErrorCode`, `RequestId` | der Anbieter beantwortet den Aufruf mit einem anderen Fehler, oder er lehnt im Test einen neuen Schlüssel ([ai.md](ai.md#schlüssel-ändern)) oder ein neues Modell ab ([ai.md](ai.md#modell-wechseln)) |
| 5013 | `AiCallFailed` | Warning | `ExceptionType` | keine lesbare Antwort: Zeitüberschreitung, Netz, Inhalt; beim Test eines Schlüssels auch eine Störung des Anbieters, bei dem eines Modells auch eine unerwartete Exception |
| 5014 | `AiAnswerUnusable` | Information | `StopReason` | die Antwort ist abgelehnt, abgeschnitten oder ohne Text |
| 5015 | `AiKeyUnreadable` | Warning | `KeyNumber` | das jetzige Zertifikat entschlüsselt einen gespeicherten Schlüssel nicht, das Backend überspringt ihn; beim Start und bei jedem Lesen der Schlüssel, also auch beim Test eines Modells |
| 5016 | `AiModelMissing` | Error | – | die Aktion hat kein [Modell](ai.md#modell-wechseln) oder eines von einem Anbieter, den diese Version nicht kennt |
| 5017 | `AiPauseChanged` | Information | `IsPaused` | ein Mensch hat die KI für alle Konten [pausiert oder wieder gestartet](ai.md#ki-pausieren), nur nach einer gespeicherten Änderung |
| 2011 | `ItemRefinementInterrupted` | Error mit Exception | – | eine Störung, meist der Datenbank, hat einen Durchgang des Diensts in der API beendet oder in ihm die Aufträge eines Zahlers aufgehalten, er pausiert 1 Minute |

Eingaben, Ergebnisse und Meldungen des Anbieters stehen in keinem dieser Logs und nicht im eigenen Span ([Sensible Daten](#sensible-daten)).

Den Verbrauch zeichnet `AiTelemetry` auf (Meter `Murmli.Backend.Ai`), nur als Zahl der Tokens, ohne Preis. Je Antwort und mit der Id des Auftrags steht der Verbrauch in `ai.usages` ([ai.md](ai.md#verbrauch)). Die Metrik:

| Instrument | Art, Einheit | Tags | Aufgezeichnet |
| --- | --- | --- | --- |
| `murmli.ai.tokens` | Histogram `{token}` | `murmli.ai.action.kind` (`refineShoppingListItem`), `murmli.ai.answer.outcome` (`answered` oder `unusable`), `murmli.ai.token.type` (`input` oder `output`) | je Antwort des Anbieters mit Verbrauch zwei Werte, auch bei einem zweiten Aufruf für denselben Auftrag; nicht für technische Fehler und nicht für den Test eines Modells im Admin-Bereich. `answered` heißt nur, dass eine vollständige Antwort kam: Ist ihr Inhalt unbrauchbar, zeigt das die Rückbuchung (`murmli.billing.bookings`) |

Die Auswertung im Admin-Bereich ([ai.md](ai.md#auswertung)) hat weder einen eigenen Log noch einen eigenen Span oder eine Metrik. Ihre Ergebnisse (Modelle, Aktionsarten, Summen und Kosten) und die Preise, mit denen sie rechnet, stehen in keinem Log, keinem Span und keiner Metrik, auch nicht mit `Telemetry:RecordSensitiveData`: EF Core loggt damit nur die Parameter der Abfragen, also Beginn und Ende des Zeitraums. `AiUsageTelemetryTests` prüft das mit und ohne den Schalter. Der Zeitraum steht als Teil der URL im Span der Anfrage (`url.query`) und sagt nichts über den Verbrauch.

Auch die [Nutzung je Konto](ai.md#nutzung-je-konto) hat weder einen eigenen Log noch einen eigenen Span oder eine Metrik, ihre Zahlen stehen in keinem davon. Konto-ID und Zeitraum kommen im Body und erscheinen nur mit `Telemetry:RecordSensitiveData` und nur als SQL-Parameter in den EF-Core-Command-Logs ([Sensible Daten](#sensible-daten)). Die URL im Span der Anfrage nennt deshalb nicht, wessen Nutzung jemand ansieht, `AdminAccountTelemetryTests` prüft das.

Auch die Endpunkte zu den Preisen der KI ([ai.md](ai.md#preise-und-kosten)) haben weder einen eigenen Log noch einen eigenen Span oder eine Metrik. Modell und Beträge eines Preises stehen nur mit `Telemetry:RecordSensitiveData` und nur als SQL-Parameter einer Änderung in den EF-Core-Command-Logs ([Sensible Daten](#sensible-daten)), sonst nirgends, auch nicht nach einer abgelehnten oder gescheiterten Änderung. `AiModelPriceTelemetryTests` prüft das mit und ohne den Schalter. Im Pfad der Anfrage steht nur die Id des Preises. Lehnt die Datenbank einen zweiten Preis für denselben Tag ab (409 `ai-model-price-exists`), loggt EF Core die Unique Violation als Error, ohne Werte; das ist erwartet und nicht unterdrückt.

Die Endpunkte zu den Schlüsseln der KI ([ai.md](ai.md#schlüssel-ändern)) haben ebenfalls keinen eigenen Span und keine Metrik, der Test eines neuen Schlüssels nur die Logs 5012 und 5013 und den Span des Aufrufs beim Anbieter, dessen URL keinen Schlüssel enthält. Der ganze Schlüssel steht nirgends, auch nicht mit `Telemetry:RecordSensitiveData` und nicht nach einer abgelehnten oder gescheiterten Änderung; Name und letzte Zeichen erscheinen nur mit dem Schalter, als SQL-Parameter ([Sensible Daten](#sensible-daten)). `AiKeyTelemetryTests` prüft das mit und ohne den Schalter. Kommt eine andere Änderung zuvor (409 `ai-keys-changed`), kann EF Core das als Fehler loggen, ohne Werte; auch das ist erwartet.

Dasselbe gilt für die Endpunkte zu den Modellen der KI ([ai.md](ai.md#modell-wechseln)): kein eigener Span und keine Metrik, vom Test eines Modells nur die Logs 5010 bis 5015 und unter der Anfrage der Span des SDK. Das Modell steht in diesem Span wie bei jedem Aufruf, sonst nur mit `Telemetry:RecordSensitiveData` als SQL-Parameter. Eintrag und Antwort des Tests stehen nur mit dem Schalter und nur im Span des SDK, sonst nirgends, auch nicht in der Antwort der API. `AiModelTelemetryTests` prüft das für Eintrag und Antwort mit und ohne den Schalter.

Die Endpunkte zur [Pause der KI](api.md#pause-der-ki) haben keinen eigenen Span und keine Metrik, nur den Log 5017. Er sagt, ob die KI pausiert ist oder wieder läuft, und trägt wie jeder Log einer Anfrage die `UserId` des Kontos, das geändert hat. Die Begründung steht nur mit `Telemetry:RecordSensitiveData` und nur als SQL-Parameter in den EF-Core-Command-Logs ([Sensible Daten](#sensible-daten)), sonst nirgends, auch nicht nach einer abgelehnten oder gescheiterten Änderung, den Anzeigenamen schreiben sie in keinen Log, keinen Span und keine Metrik. `AiPauseTelemetryTests` prüft beides mit und ohne den Schalter. Kommt eine andere Änderung zuvor (409 `ai-pause-changed`), kann EF Core das als Fehler loggen, ohne Werte; auch das ist erwartet.

### Rolle `admin`

Die Endpunkte zur [Rolle `admin`](api.md#rolle-admin) haben weder einen eigenen Log noch einen eigenen Span: Wer sie wem gegeben oder genommen hat, steht im Protokoll der Datenbank. Anzeigenamen schreiben sie in keinen Log, keinen Span und keine Metrik. Welches Konto sie nennen, steht nicht in der URL im Span der Anfrage, sondern nur mit `Telemetry:RecordSensitiveData` als SQL-Parameter in den EF-Core-Command-Logs ([Sensible Daten](#sensible-daten)). `AdminRoleTelemetryTests` prüft Anzeigenamen und URL mit und ohne den Schalter.

### Sperren von Konto und KI

Für die Endpunkte zur [Sperre der KI](api.md#sperre-der-ki) und zur [Sperre eines Kontos](api.md#sperre-eines-kontos) gilt dasselbe wie für die zur [Rolle `admin`](#rolle-admin), auch für die Begründung: Sie steht nur mit `Telemetry:RecordSensitiveData` und nur als SQL-Parameter in den EF-Core-Command-Logs, sonst nirgends, auch nicht nach einer abgelehnten oder gescheiterten Änderung. `AdminLockTelemetryTests` prüft für beide Sperren Begründung, Anzeigenamen und URL mit und ohne den Schalter. Nimmt das Bereinigen einem Eintrag wegen einer Sperre die Markierung, zeigt das nur `ItemRefinementCompleted` ([KI](#ki)), ohne Konto und ohne den Grund. Lehnt das Backend einen Beitritt ab, weil das eigene Konto gesperrt ist, steht in den Logs dazu als Grund `accountLocked`, nie warum oder von wem.

### Mindestversion der App

Zur [Mindestversion der App](api.md#mindestversion-der-app) gibt es zwei Logs, keinen eigenen Span und keine Metrik:

| Id | Event | Level | Properties | Wann |
| --- | --- | --- | --- | --- |
| 2018 | `MinimumAppVersionsUnreadable` | Warning mit Exception | – | die Mindestversionen sind nicht lesbar (Störung der Datenbank, mehr als 5 Sekunden oder ein gespeicherter Wert in falscher Form), bis zum nächsten gelungenen Lesen lehnt die API niemanden ab; einmal je gescheitertem Versuch, also höchstens alle 10 Sekunden je Instanz und nur, solange Apps fragen |
| 2019 | `MinimumAppVersionChanged` | Information | `AppPlatform`, `OldMinimumVersion`, `NewMinimumVersion` (leer ohne Mindestversion) | ein Mensch hat eine Mindestversion [festgelegt, geändert oder entfernt](api.md#mindestversionen-festlegen), nur nach einer gespeicherten Änderung |

Eine abgelehnte Anfrage hat keinen eigenen Log, sie steht nur als Request mit 403 in der Telemetrie. Die Begründung einer Änderung steht nur mit `Telemetry:RecordSensitiveData` und nur als SQL-Parameter in den EF-Core-Command-Logs ([Sensible Daten](#sensible-daten)), sonst nirgends, auch nicht nach einer abgelehnten oder gescheiterten Änderung, den Anzeigenamen schreiben die Endpunkte in keinen Log, keinen Span und keine Metrik. `MinimumAppVersionTelemetryTests` prüft beides mit und ohne den Schalter. Kommt eine andere Änderung zuvor (409 `minimum-app-version-changed`), kann EF Core das als Fehler loggen, ohne Werte; das ist erwartet.

## Export

OTLP nur mit `OTEL_EXPORTER_OTLP_ENDPOINT` (setzt Aspire im Run-Mode), Azure Monitor nur mit `APPLICATIONINSIGHTS_CONNECTION_STRING` (nur in Azure, über `WithTelemetry(applicationInsights)`). Ohne beides wird aufgezeichnet, aber nicht exportiert.

## Sensible Daten

`Telemetry:RecordSensitiveData` (Standard aus) schaltet LLM-Inhalte (`OTEL_INSTRUMENTATION_GENAI_CAPTURE_MESSAGE_CONTENT`) und SQL-Parameterwerte in den EF-Core-Command-Logs (`EnableSensitiveDataLogging`) ein. An ist er nur lokal und in Azure Dev, wo es nur Testdaten gibt (`appsettings.Development.json` und `appsettings.azure-dev.json` des AppHost). Ausnahme für Dev ([#138](https://github.com/Murmli/MurmliV2/issues/138)): Der Sync-Kern schreibt Datensätze über EF Core, mit dem Schalter tragen die EF-Core-Command-Logs deshalb auch Inhalte abgeglichener Datensätze und Anzeigenamen als SQL-Parameterwerte, in Azure Dev bis in Application Insights. Eigener Code loggt nie Inhalte. Ebenso stehen mit dem Schalter die Meldungen an die betroffenen Konten ([sync.md](sync.md#betroffene-konten)) samt Konto-IDs als Parameter von `pg_notify` in diesen Logs; eigener Code loggt sie nie. Auch die Standards der Einstellungen zu Abo und Credits stehen mit dem Schalter als Parameter des Anlegens beim Start in diesen Logs ([billing.md](billing.md#anlegen-beim-start)), ebenso der alte und der neue Wert einer Änderung im Admin-Bereich ([billing.md](billing.md#einen-wert-ändern)), bei einem Preis der KI Modell, Tag und Beträge ([ai.md](ai.md#preise-und-kosten)), bei einem Modell der KI Anbieter und Kennung davor und danach ([ai.md](ai.md#modell-wechseln)), bei einem Schlüssel der KI Name, letzte Zeichen und der verschlüsselte Wert, nie der Schlüssel selbst ([ai.md](ai.md#schlüssel-ändern)), bei der Pause der KI Richtung, Begründung und das Konto, das sie ändert ([ai.md](ai.md#ki-pausieren)), bei der Mindestversion der App Plattform, Version davor und danach, Begründung und das Konto, das sie ändert ([api.md](api.md#mindestversionen-festlegen)), sowie Mengen, Art, Anlass und Art der Aktion der Buchungen zum Kontostand, bei einer Korrektur auch Begründung und das Konto, das korrigiert ([billing.md](billing.md#korrekturen)), bei einer Änderung der Rolle `admin` das betroffene und das ändernde Konto und ob sie vergeben oder entzogen wurde ([database.md](database.md#rolle-admin)), bei einer Sperre eines Kontos oder seiner KI beide Konten, Richtung und Begründung ([database.md](database.md#sperre-der-ki)), der Suchbegriff der Kontosuche im Admin-Bereich und der Abo-Stand samt den rohen Ereignissen von RevenueCat ([billing.md](billing.md#abo-stand)). Ein neuer Schlüssel des [Schlüsselbunds](database.md#schlüsselbund) steht mit dem Schalter so in diesen Logs, wie er gespeichert wird, sein Geheimnis also nur mit dem Zertifikat verschlüsselt. Beim Bereinigen der Einkaufsliste ([KI](#ki)) tragen mit dem Schalter die Spans des SDK Eingabe und Antwort (ebenso beim Test eines Modells) und die EF-Core-Command-Logs das gespeicherte Ergebnis und den Verbrauch samt Modell und Id des Auftrags; `AddAi()` setzt die Aufzeichnung des SDK ausdrücklich, Umgebungsvariablen ändern sie nicht. Ohne den Schalter (Standard und jede andere Umgebung) loggt EF Core keine Parameterwerte, und Npgsql-Spans tragen nur das SQL mit Platzhaltern. `SyncEndpointsTelemetryTests` prüft beides über alle Vorgänge des Abgleichs samt dem Setzen des Anzeigenamens, dem Erzeugen einer Einladung, ihrer Vorschau, dem Beitritt, dem Verlassen, einem abgelehnten Entfernen, dem Beenden des Teilens und dem Bereinigen eines rohen Eintrags nach Fehlern des KI-Anbieters: Ohne den Schalter stehen Feldwerte, Anzeigenamen, `sub`, Tokens, Geheimnis und Link der Einladung und die Schlüssel des KI-Anbieters in keinem Log, keinem Span und keiner Metrik, mit ihm Feldwerte, Anzeigenamen und `sub` nur in Logs der Kategorie `Microsoft.EntityFrameworkCore.Database.Command` und Feldwerte außerdem in Spans des SDK, Tokens, Geheimnis, Link und Schlüssel weiter nirgends.

## `auth`

- Nur Traces (HTTP ein und aus, `fetch`, `pg`, Spans von Better Auth mit Scope `better-auth`), keine OpenTelemetry-Metriken und -Logs. Better Auth loggt ab `warn` auf die Konsole, Container Apps schreibt sie in den Workspace. Ebenso loggt `auth` zu jeder [Benachrichtigung von Apple](authentication.md#änderungen-am-apple-account) Art und Audience, bei einer Ablehnung nur den Fehlercode oder das unlesbare Feld und bei einer gescheiterten Löschung nur Statuscode oder Art des Fehlers. Scheitert das Speichern oder der Widerruf des [Tokens von Apple](authentication.md#token-von-apple), loggt es als Warnung nur den Grund: Pfad, Statuscode und Fehlercode von Apple, einen festen Text (etwa zum fehlenden Schlüssel) oder den Namen des Fehlers. Die API loggt einen gescheiterten Widerruf nicht. In all diesen Einträgen stehen nie `sub`, Tokens, Authorization Code, Client Secret oder der Inhalt eines JWT.
- Ausgehende Spans über `node:http`/`node:https` tragen die URL samt Query, geschwärzt werden nur Zugangsdaten und einige Signatur-Parameter (etwa `sig`, `X-Amz-Signature`). In Azure steht so die `client_id` von `backend-identity` im Span des Token-Abrufs von `@azure/identity`.
- Eingehende Spans tragen die Query mit derselben Einschränkung in `url.query` (bei einem OAuth-Callback `code` und `state`). Der Azure-Monitor-Exporter übernimmt sie nicht, im lokalen Dashboard steht sie.
- `fetch`-Spans: URL ohne Query, von den Headern nur `User-Agent`, nie der Body. Über `fetch` ruft Better Auth Anmeldeanbieter auf, derzeit bei jeder Anmeldung mit Apple bzw. Google deren Schlüssel. Bei einer Benachrichtigung von Apple ruft `auth` selbst darüber Apples Schlüssel ab (höchstens 10 Minuten im Speicher gehalten) und für eine Löschung `DELETE /v1/users/me` der API auf, deren Request steht so unter derselben Trace-ID. Für das [Token von Apple](authentication.md#token-von-apple) ruft es `/auth/token` und `/auth/revoke` bei Apple auf; Code, Token und Client Secret stehen dabei nur im Body und damit in keinem Span.
- `src/auth/src/main.ts` registriert nur die Hooks von import-in-the-middle und importiert Telemetrie und Server danach dynamisch: `node:http` wird nur instrumentiert, wenn die Hooks vor seinem ersten Import registriert sind, die Instrumentierung patcht `pg` beim Laden. `fetch` braucht keine Hooks (`diagnostics_channel`).
- Export, Propagator (W3C Trace Context ohne Baggage), Sampler und `/health`-Filter wie bei .NET, `pg`-Spans ohne Parameterwerte.
- Node läuft im Container als PID 1 und beendet sich bei SIGTERM und SIGINT nur über den eigenen Handler, der vorher die gepufferten Spans schreibt.
- `Telemetry__RecordSensitiveData` und `Logging__Console__LogLevel__Default` reicht der AppHost auch an `auth`, das sie nicht liest (harmlos).

## Tests

- Meter- und Span-Listener von `ApiHost` sind prozessweit ([Entscheidungen](#entscheidungen)): Metriken und Spans eines Hosts enthalten auch die parallel laufender Hosts. Tests in `Murmli.Backend.Api.Tests`, die Metriken auswerten oder Spans zählen bzw. ihr Vorhandensein erwarten, ohne auf die eigene Trace-ID im `traceparent` oder bei Npgsql-Spans auf die eigene Datenbank in `db.namespace` zu filtern, laufen deshalb in `[Collection<TelemetryCollection>]` ohne Parallelität. Prüfungen, dass etwas in keinem Span steht, dürfen überall alle Spans durchsuchen.
- Metriken sind erst nach `ApiHost.FlushMetrics()` vollständig, Spans und Logs erst nach dem Entsorgen des Hosts: Er beendet den Span einer Anfrage und loggt ihren Abschluss erst nach der Antwort, ein früheres Lesen kann Einträge übersehen oder mit „Collection was modified“ scheitern. Wartet ein Test bei laufendem Host auf ein Log, übergibt er `LogRecordSignal` als `logRecords`. Mit `metricSnapshots` exportiert `ApiHost` per Delta-Temporalität, ein Test wertet nur die Snapshots nach einem Flush aus (`TestMetrics`).
- Ob ein `HttpClient` Spans, Logs oder `traceparent` erzeugt, prüft nur ein Test mit dem echten Handler gegen einen `HttpListener` (`SubscriptionTelemetryTests`): Ein Stub erzeugt nie einen Span, und ASP.NET Core als Gegenseite schriebe den Pfad in die eigenen.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Kein ServiceDefaults-Template | Es hängt an jeden HttpClient einen Resilience-Handler, der den Download des Produktexports abbräche, die API zum Entfernen ist experimentell. |
| Keine Instrumentation-Pakete | ASP.NET Core und HttpClient erzeugen unter .NET 11 selbst Activities nach den Semantic Conventions. Das ASP.NET-Core-Paket zöge ASP.NET Core in den Worker des Produktimports. |
| Nur die Exporter (`Azure.Monitor.OpenTelemetry.Exporter`, in `auth` `@azure/monitor-opentelemetry-exporter`), nicht die Distros | Instrumentierung, Sampler und Propagator legen wir selbst fest. Die .NET-Distro zöge ASP.NET-Core- und SqlClient-Instrumentierung in den Worker und schaltet das Schwärzen von Query-Parametern in URLs ab. Verworfen auch: das klassische Application-Insights-SDK (abgekündigt). |
| Kein verwalteter OpenTelemetry-Agent der Container-Apps-Umgebung | Aspire 13.6.5 hat dafür keine API, der veraltete Collector bildet die Daten falsch ab ([Murmli/BackOffice#7](https://github.com/Murmli/BackOffice/issues/7)). |
| Keine native OTLP-Aufnahme von Azure Monitor | Braucht einen eigenen Collector mit Entra-Anmeldung und Rollenzuweisung und schreibt in andere Tabellen ([Murmli/BackOffice#7](https://github.com/Murmli/BackOffice/issues/7)). |
| Sampler `ParentBased` mit `HealthCheckExcludingSampler` für Root und entfernte Parents | Jeder Request außer `/health` ist über seine Trace-ID auffindbar, auch mit Sampled-Flag `00` vom Aufrufer (`ParentBased(AlwaysOn)` verwürfe ihn). Reines `AlwaysOn` ignorierte den Parent, die Npgsql-Spans des Health-Checks kämen verwaist an. Registriert nach den Exportern, sonst setzt der Azure-Monitor-Exporter seinen eigenen. Schlägt `OTEL_TRACES_SAMPLER`. |
| Baggage nie weiterreichen (`TraceContextOnlyPropagator`) | Baggage von Aufrufern kann personenbezogene Werte enthalten. Es braucht beide Registrierungen: als DI-Singleton, weil ASP.NET Core den Propagator für eingehende Requests aus DI holt, und als `DistributedContextPropagator.Current`, den HttpClient-Handler beim Erzeugen für ausgehende übernehmen. |
| `AddTelemetry()` überschreibt `OTEL_INSTRUMENTATION_GENAI_CAPTURE_MESSAGE_CONTENT` passend zu `Telemetry:RecordSensitiveData`, in Prozessumgebung und Konfiguration | Aspire setzt die Variable lokal immer auf `true`. Microsoft.Extensions.AI liest sie einmalig aus der Prozessumgebung, andere Bibliotheken aus der Konfiguration. |
| `ActivityTrackingOptions.None` | Der OpenTelemetry-Logger hängt Trace- und Span-ID selbst an, die Standardoptionen des Generic Host ergänzten sie doppelt als Scope-Attribute. |
| Host außerhalb von `RunAsync()` selbst entsorgen | Nur das Entsorgen schreibt die gepufferte Telemetrie raus (höchstens 5 s pro Signal), `StopAsync` nicht. `RunAsync()` entsorgt erst, wenn es erreicht ist, sonst gingen etwa die Logs einer beim Start der API gescheiterten Migration verloren. Doppeltes Entsorgen ist harmlos. |
| Application Insights am Workspace der Container-Apps-Umgebung | Kein zweiter Workspace (ohne `WithLogAnalyticsWorkspace` legte Aspire einen an), die Namen von Umgebung und Workspace bleiben. |
| Live Metrics aus | Zusätzliche ausgehende Verbindung mit Live-Details zu Anfragen und Exceptions, für die Dev-API ohne Nutzen. |
| `EnableTraceBasedLogsSampler = false` | Der Standard verwürfe Logs nicht aufgezeichneter Traces. Die Sampling-Optionen des Exporters (`TracesPerSecond`, `SamplingRatio`) wirken nicht, unser Sampler ersetzt seinen. |
| `DisablePersistOnShutdown`, in `auth` `disableOfflineStorage` | Ungesendetes schriebe der Exporter beim Beenden auf die Platte, die im Job und in den auf null skalierenden Apps flüchtig ist. |
| AppHost setzt `OTEL_SERVICE_NAME` im Publish-Mode | Aspire setzt ihn nur im Run-Mode. |
| Konsole in Azure erst ab `Warning` (`Logging__Console__LogLevel__Default`) | Container Apps schreibt die Konsole in denselben Workspace, Logs kämen doppelt. Warnungen bleiben, damit Abstürze beim Start sichtbar sind. Die OpenTelemetry-Logs bleiben bei `Information`. |
| Tägliche Obergrenze des Workspaces | Schutz vor Kostenspitzen. Ist sie erreicht, nimmt der Workspace bis zum Folgetag nichts mehr auf, auch keine Konsolenlogs. Mit LLM-Aufrufen erreicht Dev sie schneller, weil `Telemetry:RecordSensitiveData` die Inhalte mitschreibt. Ohne `LogAnalytics:DailyQuotaGb` keine Obergrenze. |
| Konto-Id nur unter `UserId` | Ein Name wie in `UserCreated` und `UserDeleted`, ein Filter findet Requests, Logs und Exceptions. Verworfen: zusätzlich `enduser.id` (der Exporter macht daraus `user_AuthenticatedId`). |
| Konto-Id per Middleware mit Abfrage pro angemeldeter Anfrage | Das JWT trägt nur die Better-Auth-ID. Die Abfrage legt nie ein Konto an (das bleibt `GET /v1/users/me`) und nutzt nur `MurmliDbContext`, nicht `UserRegistry`, dessen Konstruktor den `AuthServiceClient` baut; `UserRegistry` holt die Middleware nur für ein Konto ohne Anzeigenamen. |
| Aufrufe an RevenueCat ohne Spans, `traceparent` und Logs des `HttpClient` (`ActivityHeadersPropagator = null`, `RemoveAllLoggers`) | Der Pfad enthält die Konto-ID, Ids gehören nur in Logs, und Application Insights übernimmt `url.full` wörtlich. Fehler zeigen eigene Logs und Metriken, die Aufrufe fehlen dafür als Abhängigkeiten. |
| `UseExceptionHandler()` nach `UserTelemetryMiddleware` | Ohne Handler loggte Kestrel unbehandelte Exceptions ohne `UserId`. Folgen: 500 als Problem Details ([api.md](api.md#pipeline)), der Request-Span behält Status `Error`, `error.type` ist aber `500` statt des Exception-Typs. Ein Exception-Event am Span setzt ASP.NET Core 11 in keinem Fall. |
| `auth`: OpenTelemetry auf der SDK-2.x-Linie (`@opentelemetry/instrumentation-undici` 0.33.0 ist deren letzte Version) | `@azure/monitor-opentelemetry-exporter` unterstützt SDK 3.x noch nicht (sein Tag `latest` zeigt auf eine ältere Beta als die genutzte). Ausnahme von „neueste Version“, bis der Exporter SDK 3.x unterstützt. |
| `auth`: `fetch`-Spans über `@opentelemetry/instrumentation-undici`, Query per `startSpanHook` entfernt | Die HTTP-Instrumentierung sieht `fetch` nicht. Die undici-Instrumentierung schwärzt nichts, Application Insights übernimmt `url.full` wörtlich. Der Pfad bleibt. `traceparent` und `tracestate` gehen wie bei .NET an jedes Ziel, also auch an Apple und Google. |
| Perzentile des Rückstands aus Span-Attributen, Histogramme nur für Minimum und Maximum | Application Insights speichert von Histogrammen nur Summe, Anzahl, Minimum und Maximum. Verworfen: Buckets als eigene Counter (eine Zeitreihe je Bucket). |
| Keine Kind-Spans je Phase des Abgleichs | Die Npgsql-Spans zeigen die Zeiten der Datenbank; weitere Spans je Anfrage kosteten Volumen gegen die tägliche Obergrenze von Dev. |
| Werte von Metrik-Tags nur aus festen Mengen des Servers | Strings aus der Anfrage könnten Inhalte tragen und machten aus jedem Wert eine eigene Zeitreihe. Unbekannte Kommandoarten und Datentypen zählen als `unknown`. |
| Dauer des Live-Kanals nicht in `http.server.request.duration` | Eine Verbindung dauert bis rund 25 Minuten und verzerrte Mittel, Maximum und Alarme aller Anfragen der API. Die Tabelle `requests` hat sie trotzdem, weil der Request-Span bleibt und über seine Trace-ID auffindbar sein soll; Abfragen filtern ihn über den Namen. |
| Abgewiesene Anfragen zählen nur `POST /v1/sync` und `GET /v1/sync/live` selbst | Die 503 der `UserTelemetryMiddleware` gilt für jeden Endpunkt und hat ihren Log `DatabaseUnavailable`; die 415 des Routings (nur `POST /v1/sync`) sowie 401 und 403 der Anmeldung erreichen den Endpunkt nie. Alle stehen mit ihrem Status in `requests`. |
| Kommandos der Beiträge zum ersten Abgleich, des Profils des Kontos und des Kontostatus nicht in `murmli.sync.commands` | Sie laufen in der Transaktion, die den persönlichen Bereich anlegt, den Anzeigenamen vergibt oder den Kontostatus neu schreibt und die die Execution Strategy wiederholen kann, und liefern der API kein Ergebnis; den ersten Abgleich meldet `SyncAccountBootstrapped`. |
| `SyncCommandRejected` nur für Kommandos von Geräten | Ein Kommando des Servers liefert sein Ergebnis dem aufrufenden Code, `murmli.sync.commands` zählt es mit `server`. |
| `SyncScopeRemoved` höchstens 100 je Antwort | Das Token ist nicht signiert, ein gefälschtes kann bis zur Grenze des Bodys rund 26.700 unbekannte Bereiche nennen, die alle als entfernt zurückkommen. Ein Log je Bereich brächte die tägliche Obergrenze von Dev mit rund 15 Anfragen eines Kontos an ihr Ende. Ein echtes Token nennt höchstens 85 Bereiche, `murmli.sync.scopes.removed` zählt alle. |
| `murmli.sync.cleanup.last_success_time` nur im Speicher je Instanz | Der Alarm stützt sich auf `SyncCleanupCompleted`, das auch ohne laufende Instanz abfragbar ist. Der Wert ist die Uhr, mit der der Lauf begann (`TimeProvider`). |
| Tests mit Metriken ohne Parallelität, im Test Delta-Temporalität | Versuch vom 2026-11-23: Der `MeterProvider` eines Hosts zeichnete die Messwerte eines zweiten Hosts im selben Prozess mit auf, dessen Meter gleich hieß und aus dessen eigener `IMeterFactory` stammte. Nicht erneut als Filter je Host versuchen. |
