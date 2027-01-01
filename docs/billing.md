# Abo und Credits

Mengen, Preise, Dauern und Regeln zu Abo und Credits führt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) (privat), sie stehen nie in diesem Repo.

## Aufbau

`Murmli.Backend.Billing` ist die Bibliothek des Fachbereichs (ohne ASP.NET Core). `AddApi()` registriert sie mit `AddBilling()`, sie nutzt `Murmli.Backend.Data` und kennt den Sync-Kern nicht. Sie hält die [Einstellungen](#einstellungen), führt den [Kontostand](#kontostand), übernimmt den [Abo-Stand](#abo-stand) von RevenueCat und gibt [Auskunft](#auskunft) darüber, was ein Konto darf. Die [Abo-Teilung](#abo-teilung) liegt in der API, weil sie neben der Bibliothek auch den Sync-Kern braucht.

## Einstellungen

Die Werte liegen in der Tabelle `billing.settings`, ein Eintrag je Einstellung: `name` (Primärschlüssel) und `value`, beide `text`. Maßgeblich ist immer die Tabelle, so ändert ein Mensch einen Wert im [Admin-Bereich](#einen-wert-ändern) ohne Deployment und ohne Neustart. Der Standard aus der Konfiguration dient nur zum Anlegen fehlender Einträge und als Rückfall.

| Name | Erlaubt | Bedeutung |
| --- | --- | --- |
| `StartingCredits` | ganze Zahl von 0 bis 1.000.000 | [Startguthaben](#startguthaben) eines neuen Kontos in Credits |
| `RefineShoppingListItemPrice` | ganze Zahl von 1 bis 1.000.000 | Preis für das [Bereinigen](ai.md#aufträge) eines rohen Eintrags in Credits; ein geänderter gilt für Aufträge, die danach starten |
| `RenewalTolerance` | Dauer von 0 bis 7 Tagen | wie lange ein Abo nach seinem Ende aktiv bleibt, solange RevenueCat kein Ende meldet ([Abo-Stand](#stand)); ein kleinerer Wert kann [Abo-Teilungen](#abo-teilung) endgültig auflösen |
| `DepletionTolerance` | Dauer von 0 bis 7 Tagen | wie lange die [Auskunft](#auskunft) beim bisherigen Grund bleibt, nachdem der Kontostand unter die Schwelle gefallen ist; bei 0 wechselt sie sofort |
| `RevenueCatEventRetention` | Dauer von 1 bis 365 Tagen | wie lange ein [Ereignis](#ereignisse) von RevenueCat nach seinem Empfang gespeichert bleibt; ein kleinerer Wert löscht ältere endgültig |
| `RevenueCatDeletionRetention` | Dauer von 1 bis 3650 Tagen | wie lange ein [Löschvermerk für RevenueCat](#löschvermerk-für-revenuecat) nach dem letzten Löschen des Kunden bleibt; die Bedingung für den Wert steht in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23), der Code prüft sie nicht; ein kleinerer Wert löscht ältere endgültig |
| `SharedSubscriptionMaximumPersons` | ganze Zahl von 1 bis 1.000 | Höchstzahl der Personen einer [Abo-Teilung](#abo-teilung); wie gezählt wird, steht in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) |
| `SharedSubscriptionInvitationLifetime` | Dauer von 1 Minute bis 365 Tagen | wie lange eine Einladung in eine [Abo-Teilung](#abo-teilung) und das Angebot einer Liste darin gelten; ein geänderter Wert gilt für Einladungen und Angebote, die danach entstehen |
| `SharedSubscriptionJoinLifetime` | Dauer von 1 Minute bis 365 Tagen | wie lange ein Beitritt zu einer [Abo-Teilung](#abo-teilung) auf den Zahler wartet; ein geänderter Wert gilt für Beitritte, die danach entstehen |
| `SubscriptionQuota.<Produkt-Id>` | ganze Zahl von 1 bis 1.000.000 | Kontingent eines bezahlten Zeitraums in Credits, [je Produkt](#einstellungen-je-produkt); ein geänderter Wert gilt ab dem nächsten Zeitraum, schon gebuchte Kontingente bleiben |
| `SubscriptionShareable.<Produkt-Id>` | `true` oder `false` | ob sich ein Abo dieses Produkts teilen lässt ([Abo-Teilung](#abo-teilung)), [je Produkt](#einstellungen-je-produkt) |

Die Definitionen stehen in `BillingSettings` (`Settings/BillingSettings.cs`): Name, Typ und erlaubter Bereich, die Preise in `ActionPrices` unter ihrer Art der Aktion (`CreditActionKind`). Der Name ist in der Tabelle und im Standard derselbe, Groß- und Kleinschreibung zählt. Zahlen stehen ohne Tausendertrennzeichen, unabhängig von der Sprache des Servers, Dauern als `hh:mm:ss` oder `d.hh:mm:ss`: Eine Zahl allein zählt als Tage.

### Standards

`Billing:Defaults` enthält die Standards aller Einstellungen als ein JSON-Objekt, etwa `{"StartingCredits": 123, "RefineShoppingListItemPrice": 41, "RenewalTolerance": "00:41:00", "DepletionTolerance": "00:23:00", "RevenueCatEventRetention": "11.00:00:00", "RevenueCatDeletionRetention": "99.00:00:00", "SharedSubscriptionMaximumPersons": 7, "SharedSubscriptionInvitationLifetime": "6.00:00:00", "SharedSubscriptionJoinLifetime": "04:00:00", "SubscriptionQuota.prodExample": 456, "SubscriptionShareable.prodExample": true}` (erfundene Werte). Ein Wert ist Text, Zahl oder Boolean.

| Umgebung | Woher |
| --- | --- |
| Dev | GitHub-Secret `BILLING_DEFAULTS` im Environment `development`, weitergereicht über den AppHost-Parameter `billing-defaults` ([azure.md](azure.md#secret-parameter)) |
| lokal | `Parameters:billing-defaults` in `appsettings.Development.json` des AppHost, erfundene Werte ohne Produkte, nichts einzurichten; auch die Tests, die den AppHost starten, nutzen sie. Für ein Kontingent nach einem lokalen Kauf ein User-Secret ([RevenueCat lokal](#revenuecat-lokal)) |
| Tests der API und Lasttests | erfundene Werte in `ApiHost.BillingDefaults`, einzelne Tests überschreiben sie je Einstellung (`BillingDefaultsJson.With`) |
| Simulationsumgebung | eigene erfundene Werte in `SyncSimulationEnvironment` ([sync.md](sync.md#simulationsumgebung)) |

Die API startet nicht (`BillingOptionsValidator`, `ValidateOnStart`), wenn `Billing:Defaults` fehlt oder kein JSON-Objekt ist, einen Namen doppelt nennt, einen verschachtelten Wert oder `null` enthält oder wenn der Standard einer bekannten Einstellung fehlt (nie eine [je Produkt](#einstellungen-je-produkt)), sich nicht lesen lässt oder außerhalb des erlaubten Bereichs liegt. Die Meldung nennt den Schlüssel und den Namen der Einstellung, nie einen Wert. Namen, die der Code nicht kennt, übergeht die API: Der Standard einer neuen Einstellung steht schon in der Konfiguration, bevor die Version deployt wird, die sie bringt.

### Einstellungen je Produkt

Die Produkt-Id ist die Id, die RevenueCat dem Produkt gibt (`prod…`), nicht die des Stores. Sie ist je Projekt und Store eine andere, dasselbe Produkt braucht also je Store eigene Einträge. Welche Produkte es gibt, sagt nur `Billing:Defaults`: `BillingSettings.GetAll` nimmt zu den immer nötigen Einstellungen (`Required`) jeden Namen auf, der mit `SubscriptionQuota.` oder `SubscriptionShareable.` beginnt. Prüfung beim Start, Anlegen und Rückfall gelten für ihn wie für jede andere Einstellung.

- Keine von ihnen ist Pflicht, die API startet auch ohne ein einziges Produkt. Für ein Produkt ohne `SubscriptionQuota` entsteht aber kein [Kontingent](#kontingent): Jeder Auslöser loggt dann `SubscriptionQuotaMissing` mit dem Namen der fehlenden Einstellung, Abo-Stand und übrige Buchungen bleiben davon unberührt. Ein Produkt ohne `SubscriptionShareable` lässt sich nicht teilen.
- Ein neues Produkt bekommt seinen Standard, bevor es verkauft wird. Seine Einträge entstehen beim nächsten Start mit dem neuen Standard, in Dev also mit dem nächsten Deploy. Kommt der Standard zu spät, holt der nächste Auslöser danach das Kontingent des laufenden Zeitraums nach.
- Ein falsch geschriebener Anfang des Namens fällt beim Start nicht auf, die API übergeht ihn wie jeden unbekannten Namen. Beim Kontingent zeigt ihn erst `SubscriptionQuotaMissing`.

### Anlegen beim Start

`BillingSettingsSeeder` legt bei jedem Start für jede bekannte Einstellung ohne Eintrag einen mit dem Standard an, nach der Migration und der Prüfung der Standards und vor der ersten Anfrage. Bestehende Einträge überschreibt er nie, auch nicht nach einer Änderung des Standards. Starten mehrere Instanzen zugleich, entsteht jeder Eintrag nur einmal (`ON CONFLICT DO NOTHING`, [database.md](database.md#abo-und-credits)). Scheitert das Anlegen auch nach den Retries, startet die API nicht.

### Lesen

- `BillingSettingsReader` ist der einzige Weg zu einem Wert, nie `Billing:Defaults` direkt: `GetAsync(BillingSettings.StartingCredits, cancellationToken)`, für eine Einstellung je Produkt `FindAsync(BillingSettings.SubscriptionQuota(productId), cancellationToken)`. `FindAsync` liefert `null`, wenn der Standard das Produkt nicht nennt. Nur für den Admin-Bereich liest `BillingSettingsEditor` die Tabelle selbst, denn der gehaltene Stand des Readers kann älter sein als eine eben gemachte Änderung.
- Der Reader liest die ganze Tabelle über den `MurmliDbContext` des Aufrufers und hält das Ergebnis je Instanz höchstens `Billing:SettingsCacheDuration` lang (Standard 1 Minute, erlaubt 1 Sekunde bis 10 Minuten), gemessen in Echtzeit ab dem Beginn der Abfrage. Eine Änderung wirkt so auf allen Instanzen spätestens nach dieser Dauer.
- Nie in einer Transaktion mit REPEATABLE READ aufrufen: Ihr Schnappschuss kann älter sein als die Haltedauer, und der Stand gilt danach für die ganze Instanz.

### Ungültige Einträge

Der Reader prüft alle Einträge bei jedem Laden. Beide Fehler nennen die Einstellung unter `SettingName`, nie ihren Wert ([telemetry.md](telemetry.md#abo-und-credits)):

- Fehlt der Eintrag einer bekannten Einstellung, lässt er sich nicht lesen oder liegt er außerhalb des erlaubten Bereichs, gilt der Standard (`BillingSettingInvalid`). Der Admin-Bereich zeigt das samt dem ungültigen Text an, und jedes Speichern dort behebt es, auch das des Standards.
- Ein Eintrag, dessen Name nicht in `Billing:Defaults` steht, gilt nicht, denn für ihn gäbe es keinen Rückfall (`BillingSettingWithoutDefault`). Auch eine Einstellung je Produkt fehlt dann, statt mit dem Eintrag zu gelten. Im Admin-Bereich fehlt der Eintrag, ihn nennt nur das Log. Ein Mensch ergänzt den Standard oder löscht den Eintrag per SQL. Bringt ein Deploy eine neue Einstellung samt Standard, kann die alte Revision den Fehler bis zu ihrem Ende loggen, weil sie den neuen Standard nicht kennt.

### Einen Wert ändern

Nur ein Mensch ändert Werte, auch im Admin-Bereich, Agents nie. Ausgenommen sind die lokale Umgebung und Tests, dort sind alle Werte erfunden.

1. Im [Admin-Bereich](admin.md#einstellungen) der Umgebung den Wert ändern und bestätigen ([#325](https://github.com/Murmli/MurmliV2/issues/325)). Das kann jedes Konto mit [Zugang](authentication.md#zugang-zum-admin-bereich).
2. Den Wert in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) nachtragen.
3. Den Standard der Umgebung anpassen, in Dev das GitHub-Secret `BILLING_DEFAULTS`, sonst gilt nach einem ungültigen oder fehlenden Eintrag und nach dem Löschen der Datenbank wieder der alte Wert. GitHub zeigt ein Secret nicht an, deshalb immer das ganze JSON-Objekt mit allen Einstellungen neu setzen, der Admin-Bereich bietet es auf der Seite „Technik“ unter „Alle Werte für das Secret“ zum Kopieren an. Was dort fehlt, von Hand ergänzen: den Standard einer Einstellung, die erst eine neuere Version kennt, sonst startet diese nicht, und die Standards eines Produkts, das erst seit dem letzten Deploy im Secret steht, sonst startet die API ohne das Produkt, und es bekommt kein Kontingent ([Einstellungen je Produkt](#einstellungen-je-produkt)). Soll die Datenbank gelöscht werden, das geänderte Secret vorher deployen: Der Start legt nur fehlende Einträge an und nimmt dafür die Standards der laufenden Revision ([Anlegen beim Start](#anlegen-beim-start)).

Was dabei gilt (`BillingSettingsEditor`):

- Geprüft wird mit denselben Grenzen wie beim Lesen. Gespeichert ist der Wert immer in derselben Schreibweise, eine Dauer von `7` also als `7.00:00:00`.
- Die Änderung gilt ohne Neustart und auf allen Instanzen spätestens nach `Billing:SettingsCacheDuration` ([Lesen](#lesen)), der Admin-Bereich nennt diese Zeit. Eine geänderte Toleranz setzt keine Marke, der Kontostatus auf den Geräten folgt deshalb später ([Marke für den Kontostatus](#marke-für-den-kontostatus)).
- Hat inzwischen jemand anderes den Wert geändert, auch per SQL, lehnt die API die Änderung ab, und nichts ist gespeichert: Die Anfrage nennt den gespeicherten Text, den die Person gesehen hat, und nur auf ihm setzt die Änderung auf.

Per SQL nur im Notfall, wenn der Admin-Bereich nicht erreichbar ist. Den Wert prüft dann erst der Reader beim nächsten Laden, und die Änderung hinterlässt keinen Eintrag im [Protokoll](#protokoll). In der Datenbank `murmli` der Umgebung (erfundener Wert):

```sql
UPDATE billing.settings SET value = '123' WHERE name = 'StartingCredits';
```

Prüfen, dass genau eine Zeile betroffen ist (`UPDATE 1`) und nach Ablauf der Haltedauer `BillingSettingInvalid` für die Einstellung ausbleibt; dieses Log entsteht erst, wenn eine Anfrage die Einstellungen lädt. Danach weiter mit Schritt 2.

### Protokoll

Zu jeder Änderung im Admin-Bereich gehört eine Zeile in `billing.setting_changes`:

| Spalte | Inhalt |
| --- | --- |
| `setting_name` | Name der Einstellung |
| `account_id` | Konto, das geändert hat; leer, sobald es gelöscht ist |
| `changed_at` | Zeitpunkt |
| `old_value` | Text, der vorher gespeichert war, auch ein ungültiger; leer, wenn der Eintrag fehlte |
| `new_value` | neuer Text |

- Wert und Zeile entstehen zusammen oder gar nicht, in einem `SaveChangesAsync` ([database.md](database.md#einstellungen)).
- Kein Code ändert oder löscht eine Zeile, und sie bleibt ohne Frist. Das ist eine Konvention wie bei den Buchungen, die Datenbank erzwingt es nicht.
- Wird das Konto gelöscht, leert die Datenbank nur `account_id`, die Zeile bleibt ([Löschung und Sicherung](#löschung-und-sicherung)).
- Keine Zeile bekommen eine abgelehnte Änderung, das Speichern des Werts, der schon gespeichert ist, das [Anlegen beim Start](#anlegen-beim-start) und eine Änderung per SQL. Eine solche ist nur daran zu erkennen, dass der alte Wert des nächsten Eintrags nicht zum neuen des vorigen passt.
- Der Admin-Bereich zeigt die Einträge einer Einstellung, die neuesten zuerst, das Konto mit seinem aktuellen Anzeigenamen und nie mit seiner Konto-ID. Das [gemeinsame Protokoll](api.md#gemeinsames-protokoll) zeigt sie ebenso, zusammen mit den Änderungen aller anderen Bereiche. Die Konto-ID dessen, der geändert hat, nennt dort nur die Auswahl der Personen, denn ein Anzeigename ist nicht eindeutig.

### Neue Einstellung

1. Definition in `BillingSettings` samt Aufnahme in `Required`. Ein Preis steht stattdessen in `ActionPrices`: `Required` übernimmt ihn von dort, und `GET /v1/credits` zeigt ihn der App. Ein neues Produkt ist keine neue Einstellung ([Einstellungen je Produkt](#einstellungen-je-produkt)).
2. Erfundener Standard in `appsettings.Development.json` des AppHost und in `ApiHost.BillingDefaults`.
3. Zeile in der Tabelle unter [Einstellungen](#einstellungen).
4. Seite, Überschrift, Bezeichnung und Erklärung für den Admin-Bereich in `src/admin/src/app/settings/setting-text.ts`, nur mit dem, was hier steht. Ohne sie steht die Einstellung dort mit ihrem technischen Namen auf der Seite „Technik“ unter „Weitere“. Ein anderer Typ als Zahl, Dauer oder Ja/Nein braucht zusätzlich eine Eingabe im Admin-Bereich und eine Art in `BillingSettingKind`, ohne die Art scheitert dort die ganze Liste.
5. Vor dem Merge trägt ein Mensch den Startwert in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) und in den Standard jeder Umgebung ein, in Dev in das GitHub-Secret `BILLING_DEFAULTS`. Ohne ihn startet die neue Revision nicht, und fehlt das Secret ganz, bricht `deploy-backend.yml` vorher ab. Vor dem ersten Deploy einer Umgebung gilt das für alle Einstellungen der Tabelle.

## Kontostand

Den Kontostand eines Kontos in Credits führt nur `CreditLedger` (`Credits/CreditLedger.cs`, scoped). Er ist kein abgeglichener Datentyp und kommt nie über den Abgleich auf die Geräte.

| Tabelle | Inhalt |
| --- | --- |
| `billing.balances` | eine Zeile je Konto: der Sperrpunkt des Kontostands, dazu die Sperre des Kontos nach einer Erstattung (`is_refund_locked`, Regeln in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23)), der Zeitpunkt, zu dem der Kontostand zuletzt unter die Schwelle der [Auskunft](#auskunft) fiel (`depleted_at`; bleibt stehen, wenn er wieder steigt), und die Marke, dass der [Kontostatus](sync.md#kontostatus) noch nachzuziehen ist (`access_change_id`, sonst leer) |
| `billing.lots` | Chargen: je Gutschrift Art (`kind`), Menge (`amount`), Rest (`remaining`), Verfallsdatum oder keines (`expires_at`), beim [Kontingent](#kontingent) die Id des Abos bei RevenueCat (`subscription_id`) und der Beginn des bezahlten Zeitraums (`period_starts_at`), beide zusammen nur einmal über alle Konten, und, sobald ihr Verfall festgehalten ist, dessen Zeitpunkt (`expired_at`) |
| `billing.bookings` | Buchungen: Vorgang (`operation_id`), Art (`kind`), beim Verfall der Anlass (`cause`), bei Abbuchung und Rückbuchung die Art der Aktion (`action_kind`) und das Konto, das den Auftrag ausgelöst hat (`ordering_account_id`; leer, sobald dieses Konto gelöscht ist), Änderung des Kontostands mit Vorzeichen (`amount`) und Zeitpunkt (`booked_at`) |
| `billing.booking_lots` | je Buchung und Charge die Änderung ihres Rests mit Vorzeichen (`amount`) |
| `billing.corrections` | je [Korrektur](#korrekturen) ihre Begründung (`reason`) und das Konto, das korrigiert hat (`author_account_id`; leer, sobald dieses Konto gelöscht ist) |

- Der Kontostand ist die Summe der Reste aller Chargen, die zum Zeitpunkt des `TimeProvider` nicht verfallen sind. Ein Rest unter 0 zählt mit. Gespeichert ist der Kontostand nirgends.
- Er ändert sich nur durch Buchungen. Buchungen und ihre Zeilen ändert der Code nie, sie verschwinden nur mit dem Konto. Einzige Ausnahme: Wird das auslösende Konto gelöscht oder das, das korrigiert hat, leert die Datenbank `ordering_account_id` oder `author_account_id`. Jede Änderung eines Rests hat genau eine Zeile in `billing.booking_lots`: Die Summe je Charge ergibt ihren Rest, die Summe je Buchung ihren Betrag. Jede Buchung der Art `correction` und keine andere hat genau eine Zeile in `billing.corrections`. Die Tests prüfen das bei jedem Lesen über `CreditQueries`.
- Arten einer Buchung (`CreditBookingKind`): `startingCredits` (Startguthaben), `quota` (Kontingent), `debit` (Abbuchung), `reversal` (Rückbuchung), `correction` ([Korrektur](#korrekturen), das Vorzeichen des Betrags unterscheidet Gutschrift und Abzug) und `expiry` (Verfall). Anlässe eines Verfalls (`CreditExpiryCause`): `date` (Verfallsdatum), `subscription` (im Zusammenhang mit einem Abo oder einer Abo-Teilung, nach den Regeln aus [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23)) und `storeRefund` (Erstattung durch den Store). `Refund` meint im Code immer die Erstattung durch den Store, die Rückbuchung eines Auftrags heißt `Reversal`.
- Arten einer Aktion, die Credits kostet (`CreditActionKind`): `refineShoppingListItem` (Bereinigen eines rohen Eintrags der Einkaufsliste, [ai.md](ai.md#bereinigen)).

### Buchen

| Aufruf | Wirkung | Ergebnis |
| --- | --- | --- |
| `AddStartingCredits` | hängt das [Startguthaben](#startguthaben) eines neuen Kontos an den Context, ohne zu speichern | – |
| `GetOpenLotsAsync` | liefert die nicht verfallenen Chargen in der Reihenfolge, in der Abbuchungen sie nutzen, und hält dabei [fällige](#verfall) fest | Chargen, auch mit Rest 0, der Kontostand ist die Summe ihrer Reste; leer für ein Konto ohne Chargen und für ein unbekanntes Konto |
| `GetPayerAsync` | liefert das Konto, dessen Kontostand für das genannte bezahlt, ohne Sperre, also nur zum Zeigen | das Konto selbst ohne [Abo-Teilung](#abo-teilung) |
| `GetBookingsAsync` | hält auf dem Kontostand des Zahlers ebenso fällige Chargen fest und liefert danach dessen Buchungen mit einem Betrag ungleich 0, Aufträge nur, soweit sie das genannte Konto ausgelöst hat, die neuesten zuerst, ab einer Stelle im Verlauf | Buchungen mit ihren Kennungen, wie sie gespeichert sind |
| `GetUsageOfRunningPeriodAsync` | liefert, was im laufenden Zeitraum des Abos je auslösendem Konto verbraucht ist ([Abo-Teilung](#abo-teilung)), nur für die Übersicht des Zahlers; sperrt nichts und hält nichts fest | Mengen je Konto, für gelöschte Konten zusammen ohne Konto |
| `GetCoveredAccountIds` | Abfrage der Konten mit einem Kontostand über 0, zum Einbau in eine Suche nach Arbeit; sperrt nichts und hält nichts fest, die Deckung prüft `DebitAsync` erneut | `IQueryable<Guid>` |
| `GetBalancesAsync` | liefert je genanntem Konto seinen eigenen Kontostand, ob gerade ein anderes Konto für es bezahlt und ob es nach einer Erstattung gesperrt ist, nur für den Admin-Bereich; sperrt nichts und hält nichts fest | ein Stand je Konto, ein gelöschtes fehlt |
| `GetOwnBookingsAsync` | hält auf dem eigenen Kontostand des genannten Kontos ebenso fällige Chargen fest und liefert danach seitenweise alle dessen Buchungen mit einem Betrag ungleich 0, auch die Aufträge anderer, nur für den [Admin-Bereich](#lesen-für-den-admin-bereich) | wie `GetBookingsAsync`, dazu, ob ein anderes Konto den Auftrag ausgelöst hat, und bei einer [Korrektur](#korrekturen) ihre Begründung und der heutige Anzeigename des Kontos, das korrigiert hat, ohne Namen, wenn `author_account_id` leer ist |
| `DebitAsync` | Abbuchung der vollen Menge für einen [Auftrag](#aufträge) des genannten Kontos, vom Kontostand seines Zahlers, nur bei einem Kontostand über 0 und nur zusammen mit seinem Start | `Booked`, `AlreadyBooked`, `NotCovered`, `NotStarted` |
| `ReverseAsync` | Rückbuchung der Abbuchung eines Auftrags in ihre Chargen, also auf den Kontostand, der bezahlt hat | `Booked`, `AlreadyBooked`, `AccountGone` |
| `CorrectAsync` | [Korrektur](#korrekturen) am eigenen Kontostand des genannten Kontos um eine Menge mit Vorzeichen, samt Begründung und Konto, das korrigiert | `Booked`, `AlreadyBooked`, `NotCovered`, `RefundLocked`, `AccountGone` |
| `ExecuteAsync` | sperrt Konto und Kontostand und übergibt ihn einem Callback: Was der über denselben Context ändert und was er bucht, entsteht zusammen oder gar nicht | `true`, oder `false`, wenn es das Konto nicht gibt oder seine Löschung begonnen hat |
| `ExpireStartingCreditsInCurrentTransactionAsync` | bucht bei der Freigabe eines Beitritts in der Transaktion des Aufrufers, was [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) für den eigenen Kontostand vorsieht | – |
| `MarkAccessChangedAsync` | setzt in der Transaktion des Aufrufers die [Marke für den Kontostatus](#marke-für-den-kontostatus) mehrerer Konten, ohne etwas zu buchen | – |

- Reihenfolge der Chargen: Eine Abbuchung und der Abzug einer [Korrektur](#korrekturen) nehmen nur aus Chargen mit einem Rest über 0, zuerst aus der mit dem frühesten Verfallsdatum, zuletzt aus denen ohne, bei Gleichstand aus der älteren, dann nach Id.
- Rest unter 0: Nimmt eine Abbuchung mehr, als alle Chargen haben, liegt der überzogene Teil an der Charge, aus der sie zuletzt nimmt. Deren Rest bleibt unter 0, bis sie verfällt: Eine Gutschrift verrechnet nie mit ihr, weitere Abbuchungen und Abzüge überspringen sie. Der Kontostand kann deshalb trotz einer Charge mit einem Rest über 0 bei 0 oder darunter liegen, dann ist eine Abbuchung nicht gedeckt.
- Jeder Vorgang wirkt je Konto genau einmal. Seine ID (`operation_id`) wählt der Aufrufer und nimmt bei einer Wiederholung dieselbe. Ist sie schon gebucht, liefert die Einheit `AlreadyBooked` ohne jede Wirkung, auch bei anderer Menge. Aufrufer behandeln `AlreadyBooked` wie `Booked`: Es kann auch der eigene Aufruf sein, den die Execution Strategy nach einem unklaren Commit wiederholt hat. `NotCovered`, `NotStarted` und `RefundLocked` merken sich den Vorgang nicht, derselbe Vorgang kann später gebucht werden. Ob ein Auftrag schon abgebucht ist, sucht `DebitAsync` über alle Kontostände: Zwischen dem ersten Aufruf und der Wiederholung kann der Zahler gewechselt haben. Vergeben sind `starting-credits`, `quota:<Id des Abos>:<Beginn des Zeitraums in Unix-Millisekunden>`, `expiry:<Id der Charge>`, `reversal:<Id des Auftrags>`, `expiry:<Id der Charge>:<Id des Auftrags>`, `starting-credits-expiry`, `store-refund:<Id des Abos>:<Beginn des erstatteten Zeitraums in Unix-Millisekunden>`, `correction:<Vorgangs-ID>` und die Id jedes Auftrags.
- Der Callback von `ExecuteAsync` bekommt einen `LockedCreditBalance`, der nur in ihm gilt: das Konto (`AccountId`), den Zeitpunkt aller Buchungen der Einheit (`Now`, genommen unter der Sperre) und vier Methoden. `ExpireStartingCredits` lässt das Startguthaben verfallen, `ExpireRefundedAsync` bucht den Verfall nach einer Erstattung durch den Store und kann dabei das Konto sperren, `LiftRefundLock` hebt diese Sperre auf, `TryGrantQuotaAsync` schreibt das [Kontingent](#kontingent) eines bezahlten Zeitraums gut oder zieht das Verfallsdatum seiner Charge nach. Welche Chargen eine Erstattung trifft und wann das Konto gesperrt ist, regelt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23).
- Der Callback führt nur Anweisungen auf demselben `MurmliDbContext` aus: kein `SaveChanges`, keine Sperre eines Bereichs, nichts außerhalb der Datenbank. Wiederholt die Execution Strategy die Einheit, läuft er erneut.
- Ein Konto von vor dem Kontostand hat keine Zeile in `billing.balances`. Sein Kontostand ist 0, `DebitAsync` liefert `NotCovered`, ohne nach Chargen zu suchen, `ExecuteAsync` legt die Zeile an. Gibt es das Konto nicht mehr, meldet `ExecuteAsync` `false`, `CorrectAsync` `AccountGone` und `DebitAsync` `NotCovered`. `ReverseAsync` meldet `AccountGone`, wenn es die Abbuchung nicht (mehr) gibt.
- Jede schreibende Einheit bucht und speichert in `ChangeBalanceAsync`: Es hält [fällige Chargen](#verfall) fest, führt die Änderung der Einheit aus und setzt `depleted_at`, wenn der Kontostand dabei unter die Schwelle fällt, bei einem Verfall nach Datum auf dieses Datum. Kann die Einheit die [Auskunft](#auskunft) geändert haben, setzt sie dabei auch die [Marke](#marke-für-den-kontostatus).
- Die Menge einer Abbuchung muss über 0 liegen, sonst wirft `DebitAsync` eine `ArgumentOutOfRangeException` ohne den Wert. `CorrectAsync` wirft sie bei der Menge 0.

### Aufträge

Ein Auftrag ist eine einzelne Ausführung einer Aktion, die Credits kostet. Bezahlt wird er vorab, scheitert er, gibt es die Credits zurück.

- Es bezahlt der Zahler der [Abo-Teilung](#abo-teilung), zu der das auslösende Konto gehört, sonst das Konto selbst. Das entscheidet nur `DebitAsync`, unter seinen Sperren und für jeden Auftrag bei dessen Start: Wechselt der Zahler danach, ändert das an dem Auftrag nichts mehr. Wird das Konto gerade während des Starts Mitglied, antwortet `DebitAsync` mit `NotCovered`, und der Aufrufer versucht es erneut. Endet seine Mitgliedschaft gerade, bezahlt es selbst.
- Wer für wen bezahlt, sagt als Abfrage nur `GetCreditPayers` (`Extensions/MurmliDbContextExtensions.cs`): eine Zeile je Person einer Abo-Teilung, auch für den Zahler selbst. Ein Konto ohne Zeile bezahlt für sich. Für eine Abbuchung ist das nur ein Hinweis, denn die Abfrage sperrt nichts.
- Der eigene Kontostand eines Mitglieds ruht: Kein Auftrag nimmt daraus, auch wenn der Zahler nicht gedeckt ist. Ein Kontingent aus einem eigenen Abo und der Verfall nach Datum laufen darauf weiter, und nach dem Ende der Mitgliedschaft bezahlt das Konto wieder davon.

- Seine Id wählt der Aufrufer, für jeden Start eine neue. Sie ist zugleich die Id der Abbuchung (`billing.bookings.id`) und deren Vorgang.
- Den Start übergibt der Aufrufer an `DebitAsync`. Er läuft in der Transaktion der Abbuchung, nach der Prüfung der Deckung und vor der Buchung: Auftrag und Abbuchung entstehen zusammen oder gar nicht. Antwortet der Start mit `false`, bucht `DebitAsync` nichts und liefert `NotStarted`.
- Der Start führt nur Anweisungen auf demselben `MurmliDbContext` aus: kein `SaveChanges`, keine Sperre eines Bereichs, nichts außerhalb der Datenbank. Wiederholt die Execution Strategy die Einheit, läuft er erneut.
- Der Aufrufer bucht zurück, bevor er seine Spur des Auftrags löscht: Bricht es dazwischen ab, holt die Wiederholung die Rückbuchung nach oder findet sie schon gebucht.
- `ReverseAsync` braucht nur die Id des Auftrags. Kontostand, Menge, Art der Aktion und auslösendes Konto kommen aus der Abbuchung. So geht sie immer an den, der bezahlt hat, auch nach dem Ende der Mitgliedschaft oder einer Auflösung. Ist dessen Konto gelöscht, ist mit der Abbuchung auch nichts mehr zurückzubuchen (`AccountGone`).
- Die Rückbuchung ist eine Buchung mit dem Vorgang `reversal:<Id des Auftrags>`, dem umgekehrten Betrag und je Zeile der Abbuchung einer Zeile für dieselbe Charge mit umgekehrtem Vorzeichen, auch für den überzogenen Teil. So steht für jede Charge fest, was Aufträge aus ihr verbraucht haben.
- Ist eine dieser Chargen inzwischen verfallen, verfällt der zurückgebuchte Teil in derselben Einheit erneut: mit einer eigenen Buchung `expiry:<Id der Charge>:<Id des Auftrags>`, dem Anlass ihres ersten Verfalls und dem Zeitpunkt der Rückbuchung. Der Kontostand ändert sich dadurch nicht, und `expired_at` der Charge behält seinen ersten Wert.

### Startguthaben

- Legt `UserRegistry.GetOrCreateAsync` ein Konto an, entstehen mit ihm in demselben `SaveChangesAsync`, also in derselben Transaktion, seine Zeile in `billing.balances` und das Startguthaben: eine Charge ohne Verfallsdatum und die Buchung mit dem Vorgang `starting-credits`. Scheitert die Buchung, entsteht auch kein Konto. Von gleichzeitigen ersten Anfragen bucht nur die, deren Konto entsteht ([authentication.md](authentication.md#entscheidungen)).
- Die Menge ist der Wert von `StartingCredits` in `billing.settings`, gelesen über `BillingSettingsReader` und nur beim Anlegen. Eine spätere Änderung des Werts gilt für neue Konten und ändert gebuchtes Startguthaben nicht. Bei 0 entsteht nur die Zeile in `billing.balances`.
- Konten von vor [#275](https://github.com/Murmli/MurmliV2/issues/275) haben kein Startguthaben und bekommen es nicht nachträglich.

### Kontingent

Jeder bezahlte Zeitraum eines Abos bringt dem Konto einmal das Kontingent seines Produkts ([#282](https://github.com/Murmli/MurmliV2/issues/282)): eine eigene Charge, die mit dem Zeitraum verfällt. `SubscriptionRefresher` bucht es über `TryGrantQuotaAsync` in der Einheit, die auch den [Abo-Stand](#abo-stand) speichert.

- Gutgeschrieben wird, sobald RevenueCat den Zeitraum als bezahlt zeigt und solange er läuft. Zwischen dem Ende eines Zeitraums und der gemeldeten Verlängerung gibt es kein neues Kontingent, das alte ist mit seinem Datum verfallen, auch wenn das Abo noch als aktiv gilt.
- Den Zeitraum bestimmen die Id des Abos und der Beginn des bezahlten Zeitraums, nie sein Ende: Das kann der Store verschieben. Jeder Auslöser prüft den ganzen gespeicherten Stand. Findet er zu einem laufenden bezahlten Zeitraum noch keine Charge, schreibt er gut, sonst ändert er höchstens das Verfallsdatum. Doppelte Auslöser wirken so nicht zweimal, ausgebliebene und gescheiterte holt der nächste nach.
- `expires_at` folgt dem Ende des bezahlten Zeitraums: Verlängert der Store ihn, verfällt die Charge entsprechend später. Eine schon verfallene kommt nicht zurück.
- Die Menge ist der Wert von `SubscriptionQuota.<Produkt-Id>` beim Gutschreiben ([Einstellungen je Produkt](#einstellungen-je-produkt)). Eine Änderung gilt ab dem nächsten Zeitraum, gebuchte Kontingente bleiben.
- Hat schon ein anderes Konto das Kontingent des Zeitraums, bekommt dieses keines, und `QuotaGrantedToOtherAccount` meldet es ([telemetry.md](telemetry.md#abo-und-credits)). Sehen zwei Konten denselben neuen Zeitraum im selben Augenblick, gewinnt eines. Das andere scheitert am eindeutigen Index, also als 500 beim gemeldeten Kauf und bei der Abfrage im Admin-Bereich oder als späterer Versuch im Hintergrund, und findet bei der Wiederholung die Charge.
- Weil jede Charge ihr Abo nennt, lässt sich nach einer Erstattung feststellen, ob daraus etwas verbraucht ist: die Summe der Abbuchungen und Rückbuchungen an allen Chargen des Abos, auch den verfallenen, zu dem Zeitpunkt, zu dem das Backend die Erstattung erkennt. Aufträge der Mitglieder einer [Abo-Teilung](#abo-teilung) liegen an denselben Chargen und zählen mit, auch wenn die Mitgliedschaft oder das Konto des Mitglieds inzwischen beendet ist. Was daraus folgt, regelt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23).

### Verfall

- Ab genau `expires_at` zählt eine Charge nicht mehr, gemessen am `TimeProvider` und ohne Zeitplan, also auch, wenn zu dem Zeitpunkt keine Instanz der API läuft.
- Als Buchung festgehalten wird der Verfall beim nächsten Zugriff: von jeder schreibenden Einheit unter ihrer Sperre, bevor sie rechnet, und von `GetOpenLotsAsync`, das auch `GetBookingsAsync` und `GetOwnBookingsAsync` zuerst aufrufen, in einer eigenen Einheit, wenn eine fällige Charge einen Rest ungleich 0 hat. Je Charge entsteht eine Buchung mit dem Vorgang `expiry:<Id der Charge>`, dem Anlass `date` und `expires_at` als Zeitpunkt. Eine Abbuchung ohne Deckung hält ihn ebenso fest.
- Eine fällige Charge mit Rest 0 bekommt nur `expired_at`, keine Buchung.
- Verfällt eine Charge mit einem Rest unter 0, hebt die Buchung den Kontostand.
- Ein Verfall mit Anlass (`LockedCreditBalance`) ist eine Buchung mit einer Zeile je Charge mit Rest ungleich 0. Trifft er keine offene Charge, entsteht keine Buchung, haben alle getroffenen den Rest 0, eine mit dem Betrag 0.
- `LockedCreditBalance` fragt bei einem Verfall nicht, ob sein Vorgang schon gebucht ist. Verfallenes Startguthaben trifft er nicht noch einmal, und eine Erstattung bucht `SubscriptionRefresher` je Zeitraum nur einmal, weil er sie in derselben Transaktion am Abo festhält ([Stand](#stand)). Ein zweiter Verfall unter demselben Vorgang scheitert am eindeutigen Index.

### Korrekturen

Im Admin-Bereich korrigiert ein Mensch den Kontostand eines Kontos, als Gutschrift oder als Abzug und immer mit einer Begründung ([#328](https://github.com/Murmli/MurmliV2/issues/328), [Seite](admin.md#credits-korrigieren), [Endpunkte](api.md#korrekturen-von-credits)). Agents korrigieren nie, außer lokal und in Tests. Gebucht wird nur über `CreditLedger.CorrectAsync`, nie per SQL. Welche Regeln für eine Korrektur gelten, steht in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23), hier steht nur, was der Code tut.

- Sie trifft immer den eigenen Kontostand des genannten Kontos, nie den eines Zahlers. Bei einem Mitglied einer [Abo-Teilung](#abo-teilung) [ruht](#aufträge) er, die Korrektur wirkt dort erst nach dem Ende der Mitgliedschaft.
- Eine Gutschrift ist eine Charge der Art `correction` ohne Verfallsdatum und ohne Abo. Ein Abzug nimmt aus den Chargen in derselben [Reihenfolge](#buchen) wie eine Abbuchung, aber höchstens den ganzen Kontostand, sonst antwortet `CorrectAsync` mit `NotCovered` und bucht nichts. Kein Rest fällt durch ihn unter 0.
- Ist das Konto nach einer Erstattung gesperrt, bucht `CorrectAsync` weder Gutschrift noch Abzug (`RefundLocked`).
- Unter der Sperre prüft es zuerst, ob der Vorgang schon gebucht ist, dann die Sperre nach einer Erstattung, zuletzt die Deckung. Eine Wiederholung bekommt `AlreadyBooked` deshalb auch, wenn der Kontostand den Abzug inzwischen nicht mehr deckt oder das Konto gesperrt ist.
- Begründung und Konto, das korrigiert hat, stehen nur in `billing.corrections`, und nur der Admin-Bereich liest die Tabelle, für die [Buchungen eines Kontos](#lesen-für-den-admin-bereich) und für das [gemeinsame Protokoll](api.md#gemeinsames-protokoll). Die App zeigt eine Korrektur wie jede andere Buchung ohne beides ([Lesen für die App](#lesen-für-die-app)).
- Eine Korrektur lässt sich weder ändern noch löschen, eine falsche gleicht eine weitere aus.
- Die Grenzen für Menge und Begründung prüft die API ([api.md](api.md#korrekturen-von-credits)), `CorrectAsync` nur, dass die Menge nicht 0 ist.
- Bekannte Grenze: Hat das Konto, das korrigiert, selbst keine Zeile in `billing.balances` (es stammt von vor dem Kontostand und hat seitdem keine bekommen), bleibt `author_account_id` leer, und der Admin-Bereich nennt es nicht, wie ein gelöschtes.

### Sperre

- Jede schreibende Einheit ist eine eigene Transaktion, sperrt zuerst die Zeile des Kontos in `billing.balances` und liest erst danach. Buchungen desselben Kontos laufen so nacheinander, keine geht verloren ([database.md](database.md#abo-und-credits)).
- `Billing:LockTimeout` (Standard 5 s, erlaubt 1 ms bis 30 s) begrenzt das Warten. Danach endet der Aufruf nach den Retries mit einer Störung der Datenbank (`IsDatabaseDisturbance()`), ohne dass etwas gebucht ist.
- `ExecuteAsync` sperrt davor die Zeile des Kontos in `identity.users` (`FOR SHARE`). Diese Reihenfolge ist fest, die Sperre des Kontos gehört nie in den Callback: Eine Kontolöschung hält das Konto und wartet auf den Kontostand, umgekehrt entstünde ein Deadlock. Bis die Einheit endet, wartet auch die Markierung „wird gelöscht“.
- `DebitAsync` sperrt vor dem Kontostand die Zeile des auslösenden Kontos unter den Mitgliedern der Abo-Teilung (`FOR KEY SHARE`) und erfährt dabei den Zahler. Aufträge mehrerer Mitglieder laufen so bis zum Kontostand nebeneinander, jedes Ende der Mitgliedschaft wartet dagegen, bis der Start steht: Niemand bezahlt für jemanden, der schon gegangen ist. Ohne eine solche Zeile sperrt es den eigenen Kontostand und sieht danach noch einmal nach: Eine Freigabe hält diesen Kontostand als letzte Sperre, wer auf sie gewartet hat, sieht jetzt die neue Mitgliedschaft und bucht nicht.
- `ReverseAsync` sperrt nach dem Kontostand die Zeile des auslösenden Kontos in `billing.balances` (`FOR KEY SHARE`), bevor es dessen Id übernimmt. Ist das Konto inzwischen gelöscht, nennt die Rückbuchung keines, sonst scheiterte sie am Fremdschlüssel. `CorrectAsync` sperrt ebenso die Zeile des Kontos, das korrigiert.
- Reihenfolge der Sperren: Eine Einheit von `CreditLedger` ändert genau einen Kontostand und sperrt nie zugleich einen Bereich des Abgleichs. Braucht ein Vorgang beides, dann in getrennten Transaktionen. Zum Ändern sperrt nur `MarkAccessChangedAsync` mehrere Kontostände, in der Transaktion des Aufrufers, in der Reihenfolge ihrer Konto-ID und als deren letzte Sperren ([Marke für den Kontostatus](#marke-für-den-kontostatus)). Das `FOR KEY SHARE` einer Rückbuchung auf den Kontostand des auslösenden Kontos und das einer Korrektur auf den des Kontos, das korrigiert, stehen nur dessen Löschen im Weg.
- Außer `AddStartingCredits`, `ExpireStartingCreditsInCurrentTransactionAsync` und `MarkAccessChangedAsync` keine Methode innerhalb einer Transaktion des Aufrufers aufrufen, auch nicht `GetOpenLotsAsync`, `GetBookingsAsync` und `GetOwnBookingsAsync`. Eine Einheit leert den Change Tracker des Contexts vorher und nachher, ungespeicherte Änderungen des Aufrufers gingen verloren.

### Lesen für die App

`GET /v1/credits` zeigt den Kontostand mit seinen Chargen, das Kontingent des laufenden Zeitraums und die Preise, `GET /v1/credits/bookings` den Verlauf der Buchungen ([api.md](api.md#credits)).

- Beide zeigen den Kontostand, der für das Konto bezahlt, bei einem Mitglied einer [Abo-Teilung](#abo-teilung) den des Zahlers. Den Zahler (`GetPayerAsync`) und seinen Kontostand lesen sie nacheinander: Endet die Mitgliedschaft dazwischen, zeigt diese eine Antwort noch einmal den Kontostand des Zahlers.
- Aufträge stehen im Verlauf nur für den, der sie ausgelöst hat (`action_kind IS NULL OR ordering_account_id = …`): Der Zahler sieht nicht, was ein Mitglied wann getan hat, und kein Mitglied, was die anderen tun. Der Verlauf ergibt in einer Abo-Teilung deshalb für niemanden den Kontostand.
- Alle übrigen Buchungen zeigt der Verlauf jedem, für den der Kontostand bezahlt, auch [Korrekturen](#korrekturen). Ihre Begründung und wer korrigiert hat, steht in keiner Antwort an die App.
- Kontostand und Chargen kommen aus derselben Liste von `GetOpenLotsAsync`, die gezeigten Reste ergeben deshalb immer den gezeigten Kontostand. Chargen mit Rest 0 fehlen in der Antwort: Von ihnen kann nichts mehr verfallen, und aufgebrauchte Chargen ohne Verfallsdatum sammelten sich dort für immer.
- Kontingent und Ende des Zeitraums kommen aus der ersten offenen Charge der Art `quota` in dieser Liste. Gezeigt ist ihre volle Menge, nicht der Rest, auch wenn sie aufgebraucht ist. Bei zwei laufenden Abos ist es der Zeitraum, der zuerst endet, denn aus ihm nehmen Abbuchungen zuerst.
- Die Preise liest der Endpunkt über `BillingSettings.ActionPrices`, wie jede Abbuchung den ihren. So kann keine Aktion Credits kosten, ohne dass die App ihren Preis kennt.
- Der Verlauf lässt Buchungen mit dem Betrag 0 aus: Sie ändern den Kontostand nicht. Es sind Verfälle von Chargen ohne Rest und Verfälle über Chargen, deren Reste sich aufheben.
- Art, Anlass und Art der Aktion liest der Verlauf als Text, wie sie gespeichert sind, nie mit `Get`: Nach einem Rollback scheiterte sonst eine ganze Seite an einer Buchung, deren Kennung nur die neuere Version kennt. Das schützt nur Buchungen ohne eigene Charge: Eine neue Art einer Gutschrift steht auch an ihrer Charge, und die lesen beide Endpunkte und jede Abbuchung mit `Get`. Eine Version, die diese Art nicht kennt, scheitert deshalb an jedem Konto mit einer solchen offenen Charge. Hat die Charge noch einen Rest, antwortet auch `/v1/sync` mit 500, dem Konto und jedem Mitglied, für das es bezahlt.
- Das gilt für `correction`: Nach der ersten Gutschrift einer [Korrektur](#korrekturen) nie auf eine Version zurückgehen, die diese Art nicht kennt, sondern den Fehler mit einer neuen Version beheben. Die Charge hat kein Verfallsdatum, sie bleibt deshalb offen und das Konto betroffen, in den beiden Endpunkten zu Credits und bei jeder Buchung auch, wenn sie aufgebraucht ist. Während eines Deployments scheitert die alte Revision ebenso an einem Konto, das gerade eine Gutschrift bekommen hat.
- Jeder Zeitpunkt einer Buchung ist auf Millisekunden gekürzt (`TruncateToMilliseconds`). Der Cursor des Verlaufs kennt nur Millisekunden: Mit feineren Zeiten fehlten auf der nächsten Seite Buchungen aus derselben Millisekunde.

### Lesen für den Admin-Bereich

Die API nennt freigeschalteten Konten für ein einzelnes, gezielt geöffnetes Konto, wie sein Kontostand zustande kam ([#514](https://github.com/Murmli/MurmliV2/issues/514), [api.md](api.md#buchungen-eines-kontos)). `GetOwnBookingsAsync` liest dafür in Seiten wie der Verlauf der App, mit diesen Unterschieden:

- Gezeigt ist immer der eigene Kontostand, auch wenn er in einer [Abo-Teilung](#abo-teilung) [ruht](#aufträge). Was ein Zahler für das Konto bezahlt hat, fehlt, denn es steht auf dessen Kontostand.
- Aufträge stehen darin, gleich wer sie ausgelöst hat. War es ein anderes Mitglied, sagt die Antwort nur das und nie, welches. Ein leeres `ordering_account_id` gilt ebenso als anderes Konto: Das Mitglied ist gelöscht, denn mit dem eigenen Konto wären auch die Buchungen verschwunden.
- Eine [Korrektur](#korrekturen) trägt ihre Begründung und den heutigen Anzeigenamen des Kontos, das korrigiert hat.
- Alle Seiten zusammen ergeben den eigenen Kontostand, auch hier ist ein fälliger Verfall vorher gebucht.

### Löschung und Sicherung

- Kontostand, Chargen, Buchungen samt den [Korrekturen](#korrekturen) daran und die Abos des Kontos (`billing.subscriptions`) verschwinden mit dem Konto, auch ein Kontostand unter 0 ([authentication.md](authentication.md#konto-löschen)). Den Kunden bei RevenueCat löscht die Kontolöschung vorher ausdrücklich, nur der [Löschvermerk für RevenueCat](#löschvermerk-für-revenuecat) überdauert das Konto.
- Was ein gelöschtes Mitglied einer [Abo-Teilung](#abo-teilung) ausgelöst hat, bleibt auf dem Kontostand des Zahlers stehen, aber ohne Weg zum Konto: `ordering_account_id` ist dann leer. Löschen sich Zahler und Mitglied im selben Augenblick, können ihre Anweisungen dieselben Buchungen in verschiedener Reihenfolge treffen. Postgres beendet dann eine mit 40P01, und sie wird wiederholt.
- Korrekturen an anderen Konten überdauern das Konto, das korrigiert hat, ohne Weg zu ihm: Menge, Begründung und Zeitpunkt bleiben, `author_account_id` ist dann leer.
- Das [Protokoll](#protokoll) der Einstellungen (`billing.setting_changes`) überdauert das Konto, das geändert hat, ebenfalls ohne Weg zu ihm: Zeitpunkt und Werte bleiben, `account_id` ist dann leer.
- Spielt ein Mensch eine Sicherung der Datenbank ein, sind die Buchungen seit der Sicherung verloren. Das ist hingenommen ([#275](https://github.com/Murmli/MurmliV2/issues/275)), das Backend stellt sie nicht wieder her. Ausgleichen kann sie nur ein Mensch mit einer [Korrektur](#korrekturen), auch frühere Korrekturen fehlen dann. Nur das [Kontingent](#kontingent) eines noch laufenden Zeitraums schreibt der nächste Auslöser erneut gut. Einen veralteten Abo-Stand korrigiert der [Abgleich mit RevenueCat](#abgleich-mit-revenuecat), ein Abo, das die Sicherung nicht kennt, erst dessen nächstes Ereignis, ein gemeldeter Kauf oder eine [Abfrage im Admin-Bereich](api.md#abo-eines-kontos).

### Logs und Metriken

Kontostand, Mengen, Art, Anlass, Art der Aktion und auslösendes Konto einer Buchung sowie die Begründung einer [Korrektur](#korrekturen) und das Konto, das korrigiert hat, stehen in keinem Log, keinem Span-Attribut und keiner Meldung einer Exception. Abfragen vergleichen sie nie mit einem festen Wert außer 0 (`Cause != null` statt `Kind == CreditBookingKind.Expiry`), sonst stünde er im Text der Anweisung. Buchungen zählt nur eine Metrik nach ihrer Art und danach, ob ein Mitglied der [Abo-Teilung](#abo-teilung) sie ausgelöst hat, ohne Konto ([telemetry.md](telemetry.md#abo-und-credits)).

## Abo-Stand

Ob ein Konto ein Abo hat, weiß RevenueCat, das Backend hält davon eine Kopie. Vier Auslöser führen zu demselben Ablauf: ein Kauf oder eine Wiederherstellung, die die App meldet ([api.md](api.md#abo)), ein [Ereignis](#ereignisse) von RevenueCat, der [Abgleich mit RevenueCat](#abgleich-mit-revenuecat) und die Abfrage im Admin-Bereich, die ein Mensch für ein einzelnes Konto startet ([api.md](api.md#abo-eines-kontos)).

1. `SubscriptionRefresher.RefreshAsync` fragt RevenueCat nach allen Abos des Kontos, ohne offene Transaktion und ohne Verbindung zur Datenbank. Scheitert das (`RevenueCatUnavailableException`), bleibt der gespeicherte Stand, und der Auslöser versucht es später erneut. Nur die Abfrage im Admin-Bereich wiederholt allein der Mensch.
2. In einer Einheit von [`CreditLedger.ExecuteAsync`](#buchen) speichert er die Antwort und bucht, was aus dem ganzen gespeicherten Stand folgt, nie aus dem Auslöser: zuerst erkannte Erstattungen, danach, was ein laufender bezahlter Zeitraum bewirkt, darunter sein [Kontingent](#kontingent), beides nach den Regeln aus [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23). Ein verlorener, später oder doppelter Auslöser endet so im selben Stand.

### Stand

`billing.subscriptions` hat eine Zeile je Abo und Konto, sie bleibt bis zur Löschung des Kontos. Nicht selbsterklärend sind diese Spalten:

| Spalte | Bedeutung |
| --- | --- |
| `status` | Text von RevenueCat, auch ein unbekannter; `NULL`: RevenueCat führt das Abo nicht mehr für dieses Konto |
| `period_starts_at`, `period_ends_at` | Zeitraum, den RevenueCat zuletzt gezeigt hat |
| `paid_period_starts_at`, `paid_period_ends_at` | letzter Zeitraum mit bestätigter Zahlung |
| `refunded_period_starts_at` | Beginn des zuletzt erstatteten Zeitraums |
| `active_until` | Ende des Abos ohne die Toleranz, `infinity` ohne bekanntes Ende, `NULL`: nicht aktiv |
| `fetched_at` | Beginn der Anfrage, aus der die Zeile stammt |

- Aktiv ist ein Abo, solange `active_until` in der Zukunft oder weniger als `RenewalTolerance` zurück liegt. Das prüft nur die [Auskunft](#auskunft). Abos aus der Sandbox der Stores zählen wie echte.
- Reihenfolge der Antworten: Begann die Anfrage vor der, aus der eine gespeicherte Zeile des Kontos stammt, verwirft das Backend die ganze Antwort. Eine langsame ältere überschreibt so nie eine neuere. Liegt die gespeicherte Zeit dabei nach der eigenen Uhr noch in der Zukunft, stammt sie von einer Instanz mit vorgehender Uhr und sagt nichts über die Reihenfolge: Dann endet der Aufruf mit `RevenueCatUnavailableException`, als wäre RevenueCat nicht erreichbar.
- Toleranz: Rund um eine Verlängerung zeigt RevenueCat mitunter keinen Zugang, ohne ein Ende zu melden. Dann behält das Abo sein bisheriges Ende, und ab ihm läuft `RenewalTolerance`. Ein gemeldetes Ende (`expired`) gilt sofort, ebenso ein fehlender Zugang mitten im Zeitraum.
- Bestätigte Zahlung: Bezahlt ist ein Zeitraum erst, wenn RevenueCat ihn als `active` zeigt, mit Zugang, ohne ausstehende Zahlung, mit einem Ende in der Zukunft und einem Beginn nicht vor dem zuletzt bezahlten. Der Zahlungsaufschub eines Stores (`in_grace_period`) hält das Abo dagegen nur aktiv und ändert am bezahlten Zeitraum nichts, auch wenn RevenueCat dabei schon den nächsten zeigt. Liegt das gezeigte Ende im Aufschub in der Vergangenheit, gilt das Abo ohne Ende als aktiv, bis eine Antwort etwas anderes sagt.
- Erstattung: RevenueCat nennt sie in seiner Antwort nicht. Erkannt ist sie, wenn das Abo `expired` ist und keinen Zugang gibt, obwohl der gespeicherte bezahlte Zeitraum noch mehr als eine Minute läuft; das Ende in der Antwort zählt nicht, RevenueCat kann es verkürzen. Danach ist das Abo inaktiv, bis ein späterer Zeitraum bezahlt ist, was immer die Antworten bis dahin zeigen.
- Nicht mehr geführt: Fehlt ein gespeichertes Abo in der Antwort, etwa nach einer Übertragung auf ein anderes Konto, ist das keine Erstattung. `status` wird `NULL` und das Abo inaktiv, nur rund um sein Ende gilt noch die Toleranz.

### Anbindung an RevenueCat

`RevenueCatClient` nutzt die REST-API v2 und legt bei RevenueCat nie etwas an. Den Abo-Stand liest er so:

1. `GET projects/{Projekt}/customers/{Konto-ID}/subscriptions`, alle Seiten.
2. Bei 404 `GET projects/{Projekt}/customers?search={Konto-ID}`, weil die Konto-ID nur ein Alias des Kunden sein kann, danach Schritt 1 für jeden Treffer. Treffer mit der ID eines anderen Kontos gehören diesem und zählen nicht. Antwortet die Suche mit 200 und ohne Treffer, hat das Konto keine Abos.

Den Kunden löscht er auf demselben Weg: `DELETE projects/{Projekt}/customers/{Konto-ID}`, bei 404 die Suche aus Schritt 2 und danach ein `DELETE` für jeden Treffer, auch für eine anonyme Kennung von RevenueCat. Antwortet die Suche mit 200 und ohne Treffer, gibt es keinen Kunden, auch das ist ein Erfolg. RevenueCat löscht asynchron, das Backend wartet nur die Annahme ab (200). Noch nicht am echten RevenueCat geprüft ist, ob das Löschen einen Kunden über einen Alias findet; dieser Satz entfällt mit der Prüfung.

Alles andere (429, 423, 5xx, Ablehnung, Zeitüberschreitung, Netz, unlesbarer Inhalt, auch 404 bei der Suche und beim Löschen eines Treffers) wird zur `RevenueCatUnavailableException`. Nur bei 429, dem Limit des ganzen Projekts, nennt sie eine Wartezeit (`RetryAfter`). Die Art des Fehlers steht in Log und Metrik ([telemetry.md](telemetry.md#abo-und-credits)).

| Konfiguration | Standard | Bedeutung |
| --- | --- | --- |
| `RevenueCat:ApiKey`, `RevenueCat:ProjectId` | – | API-Schlüssel und Projekt; der Schlüssel braucht die Rechte `customer_information:subscriptions:read` und `customer_information:customers:read_write` (Suchen und Löschen) |
| `RevenueCat:WebhookAuthorization`, `RevenueCat:WebhookSigningSecret` | – | Wert des Headers `Authorization` und Geheimnis der Signatur, mit denen RevenueCat [Ereignisse](#ereignisse) zustellt; der erste beginnt nie mit `Bearer `, sonst hielte die API ihn für eine Anmeldung |
| `RevenueCat:BaseAddress` | `https://api.revenuecat.com/v2/` | Adresse der API |
| `RevenueCat:RequestTimeout` | 10 s | Zeitgrenze je Aufruf, 1 ms bis 1 Minute |
| `RevenueCat:ReconciliationInterval` | 6 h | Abstand des [Abgleichs](#abgleich-mit-revenuecat) je Konto, 1 Minute bis 7 Tage |
| `RevenueCat:BackgroundEnabled` | an | Verarbeitung im Hintergrund, aus in `ApiHost` und den Lasttests |

Ohne einen der vier Werte ohne Standard startet die API nicht. Sie kommen aus den Secret-Parametern des AppHost ([azure.md](azure.md#secret-parameter)), lokal aus dessen User-Secrets.

### RevenueCat lokal

| User-Secret des AppHost | Wert |
| --- | --- |
| `Parameters:revenuecat-api-key`, `Parameters:revenuecat-project-id` | aus dem RevenueCat-Projekt `local`; erfundene Werte reichen zum Starten, ein gemeldeter Kauf, die Abfrage im Admin-Bereich und jede Kontolöschung scheitern dann aber mit 502 (RevenueCat lehnt den Schlüssel ab), nach der Löschung bleibt das Konto markiert |
| `Parameters:revenuecat-webhook-authorization`, `Parameters:revenuecat-webhook-signing-secret` | erfunden, das Projekt `local` hat keinen Webhook |
| `Parameters:billing-defaults` | nur für ein [Kontingent](#kontingent) nach einem lokalen Kauf: das ganze JSON-Objekt aus `appsettings.Development.json` des AppHost, dazu `SubscriptionQuota.<Produkt-Id>` mit der Id des Produkts im Projekt `local`. Die echte Id gehört nie ins Repo, deshalb steht dort kein Produkt |

Ohne Webhook kommt lokal kein Ereignis an. Ein Abo erscheint dort nur, wenn die App den Kauf meldet oder ein Mensch das Konto im [Admin-Bereich](api.md#abo-eines-kontos) abfragt, spätere Änderungen findet von selbst allein der [Abgleich](#abgleich-mit-revenuecat), und einen gelöschten Kunden löscht ein lokales Backend nie erneut. Zum Testen lässt sich `RevenueCat:ReconciliationInterval` in `src/backend/Murmli.Backend.Api.Host/appsettings.Development.json` bis auf 1 Minute senken.

### Ereignisse

RevenueCat meldet Änderungen per Webhook an `POST /v1/revenuecat/events` ([api.md](api.md#abo)). Der Endpunkt prüft und speichert nur, verarbeitet wird ein Ereignis von `RevenueCatRunner`, den der Hintergrunddienst `RevenueCatService` der API alle 5 Sekunden startet.

- `billing.revenuecat_events` hält die rohen Bytes, auch unlesbare. Ein unlesbares Ereignis meldet der Log `RevenueCatEventUnreadable`, es bleibt bis zum Ende der Aufbewahrung liegen.
- Ein Ereignis sagt nur, nach welchen Konten zu fragen ist. Gelesen werden sie aus `app_user_id`, `original_app_user_id`, `aliases`, `transferred_from` und `transferred_to`, und nur Werte in der Form einer Konto-ID. Typ und Gründe des Ereignisses ändern nichts, auch nicht die einer Erstattung. Für unbekannte Konten und solche, deren Löschung begonnen hat, fragt das Backend nicht nach dem Abo-Stand und ändert bei sich nichts, einen Kunden mit [Löschvermerk](#löschvermerk-für-revenuecat) löscht es erneut.
- Jedes Ereignis wirkt einmal, erkannt an seiner Id (`event_id`). Eine Instanz belegt es für 2 Minuten, endet sie vorher, übernimmt es danach eine andere.
- Scheitert es für ein Konto, bekommen die übrigen trotzdem ihren Stand, danach kommt das ganze Ereignis erneut an die Reihe: nach so langer Zeit, wie es alt ist (mindestens 30 Sekunden, höchstens 1 Stunde), bei 429 nicht vor der genannten Wartezeit. Eine 429 beendet außerdem den Durchgang für alle Ereignisse.
- Vom verarbeiteten Ereignis bleibt nur die Zeile ohne Inhalt. `RevenueCatEventRetention` nach dem Empfang verschwindet jede Zeile, auch eine nicht verarbeitete. An einem Konto hängen die Zeilen nicht, sie gehen deshalb nicht mit seiner Löschung ([authentication.md](authentication.md#konto-löschen)).

### Abgleich mit RevenueCat

Ein Ereignis kann ausbleiben. `RevenueCatRunner` fragt deshalb nach den Ereignissen auch regelmäßig nach den gespeicherten Abos.

- Fällig ist ein Konto, wenn die letzte Anfrage `RevenueCat:ReconciliationInterval` her ist, und früher, wenn ein gezeigter Zeitraum zu Ende ist: 1 Minute danach und dann jeweils nach so langer Zeit, wie das Ende bei der letzten Anfrage her war. Der App Store bucht eine Verlängerung bis zu einem Tag vorher ab, RevenueCat zeigt den neuen Zeitraum aber erst, wenn er beginnt, und meldet das nicht.
- Ein abgelaufenes Abo (`expired`) fragt der Abgleich noch ab, bis eine Anfrage einen Tag nach dem Ende des bezahlten Zeitraums liegt, denn auch nach einer Erstattung kann es sich verlängern. Ein nicht mehr geführtes fragt er ab, solange sein Zeitraum oder die Toleranz läuft.
- Einmal je Minute läuft ein Durchgang auf genau einer Instanz, mit höchstens 100 Konten, die mit der ältesten Anfrage zuerst. Vor jedem Konto kommen neue Ereignisse an die Reihe. Eine 429 beendet den Durchgang, jeder andere Fehler überspringt nur das Konto.
- Er läuft nur, während die API läuft. In Dev skaliert sie auf null, dort wartet er, bis eine Anfrage oder ein Ereignis sie startet.
- Jedes Konto, dessen gespeicherten Stand er ändert, zählt als Abweichung ([telemetry.md](telemetry.md#abo-und-credits)). Nicht jedes Mal fehlte ein Ereignis oder kam zu spät: Auch eine früh abgebuchte Verlängerung im App Store und das Ende der Toleranz stellt regelmäßig erst er fest.

### Löschvermerk für RevenueCat

Eine Kontolöschung löscht auch den Kunden bei RevenueCat ([authentication.md](authentication.md#konto-löschen)), beendet aber kein Store-Abo. Eine Verlängerung, eine Wiederherstellung oder das SDK auf einem Gerät kann den Kunden deshalb unter der gelöschten Konto-ID neu anlegen.

- Für ein Konto mit Abo-Stand schreibt `RevenueCatCustomerRemover` vor dem Aufruf bei RevenueCat eine Zeile in `billing.revenuecat_deletions`: nur die Konto-ID und den Zeitpunkt. Eine Wiederholung setzt den Zeitpunkt neu. Für ein Konto ohne Abo-Stand schreibt er nichts.
- Die Zeile hängt an keinem Konto und überdauert es, eine bewusste Ausnahme von der Löschung mit dem Konto. Der Löschvermerk der Kontolöschung (`identity.deleted_users`) taugt dafür nicht: Er nennt nur die Kennung aus `auth` und verschwindet nach 24 Stunden.
- Nennt ein [Ereignis](#ereignisse) in einem seiner Felder eine Konto-ID, die unbekannt ist oder deren Konto gerade gelöscht wird, und gibt es zu ihr einen Löschvermerk, löscht `RevenueCatRunner` den Kunden erneut, mit demselben Aufruf samt Suche wie die Kontolöschung. Danach setzt er den Zeitpunkt des Löschvermerks neu, die Frist beginnt also von vorn. Scheitert der Aufruf, kommt das Ereignis später wieder an die Reihe.
- Ohne Löschvermerk löscht das Backend nichts und schreibt die Konto-ID nur ins Log (`RevenueCatCustomerUnknown`, [telemetry.md](telemetry.md#abo-und-credits)). Das gilt auch für Konten, die nach dem Einspielen einer Sicherung fehlen ([azure.md](azure.md#sicherung-einspielen)).
- Kennungen, die nicht die Form einer Konto-ID haben, etwa die anonymen von RevenueCat (`$RCAnonymousID:…`), lösen nie ein Löschen aus. Gelöscht wird ein Kunde mit einer solchen Kennung nur, wenn die Suche ihn zu einer Konto-ID findet.
- `RevenueCatDeletionRetention` nach dem Zeitpunkt gilt der Löschvermerk nicht mehr, der nächste Durchgang des [Abgleichs](#abgleich-mit-revenuecat) entfernt ihn.
- Ein laufendes Abo gehört bei RevenueCat bis zum erneuten Löschen weiter zur gelöschten Konto-ID, so lange lässt es sich unter einem neuen Konto auch nicht wiederherstellen. Dass ein aktives Abo nie das Konto wechselt, ist eine Annahme, die noch in der Sandbox zu prüfen ist; dieser Satz entfällt mit der Prüfung.

## Auskunft

Was ein Konto darf, beantwortet `AccountAccessReader.ReadAsync` (`Access/AccountAccessReader.cs`, [#133](https://github.com/Murmli/MurmliV2/issues/133)): ob es schreiben, teilen und einen Besitz übernehmen darf, dazu die Kennung eines Grunds (`subscription`, `credits` oder `none`) und ob das Konto nach einer Erstattung gesperrt ist. Die Regeln dafür stehen in [Murmli/BackOffice#17](https://github.com/Murmli/BackOffice/issues/17) und [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23). Außerdem nennt die Antwort für den Kontostatus, ob die [KI des Kontos gesperrt](ai.md#ki-eines-kontos-sperren) ist, das ändert an Rechten und Grund nichts, und ob das [Konto selbst gesperrt](authentication.md#konto-sperren) ist. Einziger Aufrufer der Methode ist `AccountAccessSource` in der API, das daraus den [Kontostatus](sync.md#kontostatus) des Abgleichs macht.

- Sie antwortet nur aus eigenen Daten: den beiden Toleranzen aus den [Einstellungen](#einstellungen) und einer Anweisung auf `identity.users`, `billing.balances`, `billing.subscriptions`, `billing.lots` und die Tabellen der [Abo-Teilung](#abo-teilung). Sie sperrt und bucht nichts, deshalb darf sie auch in einer Transaktion laufen, die einen Bereich des Abgleichs sperrt. Die Methoden von `CreditLedger` dürfen das nicht.
- Was von der Zeit abhängt, wertet sie bei jeder Frage am `TimeProvider` aus, ohne Zeitplan: Ein Abo gilt bis `RenewalTolerance` nach `active_until` ([Stand](#stand)), eine Charge genau bis `expires_at`, auch wenn ihr Verfall noch nicht gebucht ist.
- Ein Mitglied einer [Abo-Teilung](#abo-teilung) bekommt den Grund `subscription` auch über das Abo des Zahlers, mit derselben Toleranz. Endet dieses nur durch die Zeit, endet damit auch dieser Grund seiner Mitglieder, ohne dass jemand etwas schreibt.
- Kontostand und `depleted_at` liest die Methode bei einem Mitglied vom Kontostand des Zahlers (`GetCreditPayers`), nie vom eigenen: Der ruht, solange die Mitgliedschaft besteht ([Aufträge](#aufträge)). Eigenes Abo und eigene Sperre bleiben die des Mitglieds.
- Fällt der Kontostand unter die Schwelle, wechselt die Antwort erst nach `DepletionTolerance`, gleich aus welchem Anlass er gefallen ist. Die Frist beginnt mit `depleted_at`. Ist ein fälliger Verfall noch nicht gebucht, berechnet die Auskunft denselben Zeitpunkt aus den offenen Chargen: das Datum des letzten Verfalls, der den Kontostand unter die Schwelle gebracht hat.
- Eine Sperre nach einer Erstattung gilt sofort, ohne eine der beiden Toleranzen. Wie sie bei Mitgliedern einer Abo-Teilung wirkt, regelt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23), die Vorgänge der Abo-Teilung schreiben sie nie.
- Ist das Konto von Hand [gesperrt](authentication.md#konto-sperren), nennt die Antwort kein Recht mehr. Grund und Sperre nach einer Erstattung bleiben, wie sie ohne diese Sperre wären. Was sie für Abo, Credits und Abo-Teilung bedeutet, regelt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23).
- Welches Produkt ein Abo hat und ob es für das Produkt [Einstellungen](#einstellungen-je-produkt) gibt, spielt für diese Methode keine Rolle.
- Ob ein Konto ein aktives Abo hat, das sich teilen lässt, beantwortet `HasShareableSubscriptionAsync` desselben Readers, mit derselben Toleranz und `SubscriptionShareable` des Produkts. Danach fragt nur die [Abo-Teilung](#abo-teilung), bei jedem Vorgang neu.
- Alle gespeicherten Abos eines Kontos, je mit der Angabe, ob es aktiv ist, liest `GetSubscriptionsAsync` desselben Readers, mit derselben Toleranz. Das nutzt nur der [Admin-Bereich](api.md#abo-eines-kontos). Das Abo eines Zahlers zeigt sie bei einem Mitglied nicht.
- Nur ob ein Konto gesperrt ist, beantwortet `IsLockedAsync`, für den Zahler einer Abo-Teilung beim Einladen und Freigeben.

### Marke für den Kontostatus

Geräte erfahren die Auskunft über den [Kontostatus](sync.md#kontostatus) des Abgleichs. Ihn darf keine Einheit am Kontostand selbst schreiben, denn sie hielte dann zugleich die Sperre eines Bereichs. Stattdessen setzt `ChangeBalanceAsync` in derselben Transaktion wie die Buchung `billing.balances.access_change_id` auf eine neue zufällige Id, und `AccountStatusService` in der API schreibt den Kontostatus danach neu:

- Die Marke setzt jede Einheit, in der der Kontostand die Schwelle überschreitet oder unterschreitet, verglichen je zwischen dem Stand mit fälligen Chargen, dem nach ihrem Verfall und dem nach der Änderung. Nur Anfang und Ende zu vergleichen reicht nicht: Der Kontostatus kann einen Verfall schon zeigen, den erst eine Gutschrift bucht. Ebenso jede Einheit, die die Sperre nach einer Erstattung ändert oder eine Antwort von RevenueCat speichert, auch eine unveränderte: Seit der letzten kann das Abo allein durch die Zeit geendet haben.
- Auch Entfernen, Austritt und Auflösung einer [Abo-Teilung](#abo-teilung) ändern die Auskunft, ohne etwas zu buchen, und die Freigabe, gleich ob sie bucht, ebenso das Sperren und Entsperren eines [Kontos](authentication.md#konto-sperren) oder seiner [KI](ai.md#ki-eines-kontos-sperren). Dafür markiert `CreditLedger.MarkAccessChangedAsync` die betroffenen Konten in der Transaktion des Aufrufers. Fehlt einem Konto die Zeile in `billing.balances`, legt die Anweisung sie an, Startguthaben entsteht dabei nicht. Ein Konto, das gerade gelöscht wird, überspringt sie.
- Eine Marke zu viel schadet nicht, dann ist nichts zu schreiben: Von den Mitgliedern eines markierten Zahlers bekommen so nur die einen neuen Kontostatus und einen Anstoß, deren Auskunft sich ändert. Je Konto ist höchstens eine offen, eine neue Id ersetzt die alte.
- Der Dienst sucht alle 2 Sekunden nach Marken (`CreditLedger.GetAccessChangesAsync`). Je Konto prüft er zuerst, ob es Zahler einer [Abo-Teilung](#abo-teilung) ist (`SharedSubscriptionMembership.FollowPayerAsync`), denn mit seiner Auskunft kann sich die der Mitglieder ändern: Die Abo-Teilung wird aufgelöst, oder ihre Mitglieder bekommen selbst eine Marke. Danach schreibt er den Kontostatus des Kontos in dessen eigener Transaktion und nimmt zuletzt die Marke zurück (`CompleteAccessChangeAsync`), nur wenn noch dieselbe Id dort steht. Ein Absturz dazwischen wiederholt so nur, was nichts mehr ändert, und eine Buchung während des Schreibens behält ihre eigene Marke.
- Zwei Instanzen dürfen dasselbe Konto bearbeiten: Die Sperre des persönlichen Bereichs reiht sie, die zweite findet nichts mehr zu schreiben.
- Scheitert ein Konto, kommen die übrigen trotzdem an die Reihe. Danach loggt der Dienst den ersten Fehler (`AccountStatusInterrupted`, [telemetry.md](telemetry.md#abo-und-credits)) und pausiert 1 Minute, die Marke bleibt stehen.
- Ändert sich die Auskunft nur durch die Zeit oder eine Einstellung, entsteht keine Marke, ebenso wenig durch die [Pause der KI](ai.md#ki-pausieren), die nur den Kontostatus ändert. Das gleicht die nächste Anfrage des Kontos an `/v1/sync` aus, bei einem Abo zusätzlich der [Abgleich mit RevenueCat](#abgleich-mit-revenuecat).
- `AccountStatus:BackgroundEnabled` schaltet den Dienst ab, wie in `ApiHost`.

## Abo-Teilung

Ein Zahler lädt per Link in seine Abo-Teilung ein, andere Konten fragen damit einen Beitritt an, und er gibt ihn frei. Mitglieder kann er entfernen, und sie können austreten. Wer dazugehört, kann seine Listen allen anderen Personen anbieten, statt jede einzeln einzuladen („Mit der Familie teilen“) ([#286](https://github.com/Murmli/MurmliV2/issues/286)). Wer einladen und beitreten darf und wie gezählt wird, regeln [Murmli/BackOffice#17](https://github.com/Murmli/BackOffice/issues/17) und [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23). Der Code liegt in `Murmli.Backend.Api/SharedSubscriptions`, die Endpunkte beschreibt [api.md](api.md#abo-teilung), Transaktionen und Sperren [database.md](database.md#abo-teilung).

| Tabelle | Eine Zeile je | Inhalt |
| --- | --- | --- |
| `billing.shared_subscriptions` | Abo-Teilung | Konto des Zahlers, höchstens eine je Konto |
| `billing.shared_subscription_members` | Person einer Abo-Teilung, auch für den Zahler | Konto, höchstens eine Zeile je Konto über alle Abo-Teilungen |
| `billing.shared_subscription_invitations` | Einladung | SHA-256 des Geheimnisses, Ablauf, `is_revoked` |
| `billing.shared_subscription_joins` | Person und Abo-Teilung, in die sie beitreten will | Konto, `state` (`waiting`, `approved`, `declined`, `expired` oder `withdrawn`), `ends_at` |
| `billing.scope_offers` | Bereich des Abgleichs (Liste) und Person, der er angeboten ist | wer ihn anbietet, Ablauf, `answer` (leer, `accepted` oder `declined`) |

- Zahler ist, wer selbst ein aktives Abo eines teilbaren Produkts hat ([Auskunft](#auskunft)) und zu keiner anderen Abo-Teilung gehört. Das fragt jeder Vorgang neu, gespeichert ist es nirgends.
- Die erste Einladung eröffnet die Abo-Teilung: Sie legt ihre Zeile und die des Zahlers unter den Mitgliedern an. Vorher ist nichts gespeichert.
- Lässt sich das Produkt des Zahlers nicht mehr teilen, bleibt die Abo-Teilung. Was nur der Zahler darf, antwortet dann „nicht der Zahler“, und seine Einladungen sind unbekannt, bis er wieder ein aktives teilbares Abo hat. Austreten kann er immer.
- Eine Einladung gilt für alle, die sie öffnen, bis `SharedSubscriptionInvitationLifetime` nach dem Erzeugen, eine neue ändert an älteren nichts. Zurückziehen setzt `is_revoked` und löscht die Zeile nicht: So bekommt, wer schon dazugehört oder wartet, auch mit dem alten Link noch seinen Stand.
- Ein Beitritt wartet bis `SharedSubscriptionJoinLifetime` nach der Anfrage auf den Zahler, unabhängig von der Einladung. `ends_at` ist erst sein Ablauf, danach der Zeitpunkt, zu dem er geendet hat. Ob er abgelaufen ist, liest jede Abfrage aus der Zeit, kein Lauf muss dafür pünktlich sein. Eine neue Anfrage ersetzt den beendeten Beitritt derselben Person zur selben Abo-Teilung, ein Konto kann in mehreren zugleich warten.
- Mitglied wird ein Konto erst mit der Freigabe durch den Zahler. Ob es beitreten kann, prüfen Vorschau, Anfrage und Freigabe mit derselben Methode (`SharedSubscriptionReader.ReadJoinRejectionAsync`), die Freigabe unter den Sperren des Kontos und der Abo-Teilung: Gleichzeitige Freigaben überschreiten so weder die Höchstzahl, noch bringen sie ein Konto in zwei Abo-Teilungen. Scheitert eine Freigabe daran, wartet der Beitritt weiter.
- Ein freigegebener Beitritt bleibt als Zeile stehen, bis das Aufräumen ihn wie jeden beendeten entfernt. An der Mitgliedschaft ändert das nichts, sie ist die Zeile unter den Mitgliedern.
- Beitritte und Mitglieder ändert nur `SharedSubscriptionMembership` (die Zeile des Zahlers legt die erste Einladung an). Alle Vorgänge an einem Beitritt, Entfernen und Austritt laufen mit Vorgangs-ID über `SyncOperationRunner` ([sync.md](sync.md#mitgliedschaft)); vor der Suche nach der Einladung fragt die Anfrage dort nach einem gespeicherten Ergebnis, damit eine Wiederholung auch ohne die Einladung ihren ersten Ausgang bekommt.
- Eine Freigabe bucht in derselben Transaktion, was [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) für den eigenen Kontostand des neuen Mitglieds vorsieht, höchstens einmal je Konto. Anfrage, Ablehnen, Zurückziehen und Ablauf buchen nichts, ebenso eine gescheiterte Freigabe. Am Kontostand des Zahlers ändert sie nichts. Der Kontostand des Mitglieds ist ihre letzte Sperre, gezählt wird die Buchung nach dem Commit (`RecordCommittedBookings`).
- Aufträge der Mitglieder bezahlt der Zahler ([Aufträge](#aufträge)). Freigabe, Entfernen, Austritt und Auflösung ändern den Zahler ab dem nächsten Start, schon laufende Aufträge bleiben bei dem, der sie bezahlt hat. Kein Vorgang muss dafür etwas anstoßen: Liegengebliebene Einträge findet die Suche des Bereinigens über den Zahler von jetzt ([ai.md](ai.md#aufträge)).
- Der Zahler sieht in der Übersicht, welchen Anteil am Verbrauch jede Person hat (`CreditLedger.GetUsageOfRunningPeriodAsync`): Abbuchungen minus Rückbuchungen an den offenen Chargen seines Abos, deren Verfallsdatum noch nicht erreicht ist, je auslösendem Konto. Verbrauch aus anderen Chargen zählt nicht, und die Rückbuchung eines Auftrags aus einem früheren Zeitraum ändert nichts. Wer kein Mitglied mehr ist, zählt zusammen mit gelöschten Konten zu den ehemaligen, ohne Namen. Die Antwort nennt nur ganze Prozent, die Mengen verlassen den Server nicht.
- Entfernen und Austritt löschen die Zeile des Mitglieds. An Listen ändern sie nichts, außer der Zahler wählt beim Entfernen auch seine Listen: Dann verschwinden zuerst alle Angebote an die Person, danach entfernt der Kern sie aus jeder Liste, die dem Zahler gehört (`SyncMembership.RemoveMemberAsync`), und erst zuletzt endet die Mitgliedschaft. Die Angebote zuerst, weil das auf eine gerade laufende Annahme wartet: Gelesen werden die Listen erst danach, auch die eben dazugekommene. Die Mitgliedschaft zuletzt, damit nach einem Abbruch dazwischen eine Wiederholung den Rest noch findet. Tritt die Person währenddessen per Link einer Liste bei, bleibt sie darin.
- Aufgelöst wird eine Abo-Teilung, wenn der Zahler austritt, sein Konto löscht oder sein Abo endet, nie durch einen Beitritt. Das ist eine Transaktion: Wartende Beitritte werden `expired`, die Zeile der Abo-Teilung verschwindet samt Mitgliedern, Einladungen und den Angeboten zwischen ihnen, und die bisherigen Mitglieder bekommen eine [Marke für den Kontostatus](#marke-für-den-kontostatus). An Listen ändert sich nichts. Die Auflösung ist endgültig: Lädt der Zahler danach wieder ein, ist es eine neue Abo-Teilung.
- Ob das Abo des Zahlers geendet hat, entscheidet nur die letzte Antwort von RevenueCat: Kein Abo in `billing.subscriptions` hat ein `active_until` nach ihrem Zeitpunkt `fetched_at` minus `RenewalTolerance`. Das gilt für Ablauf, Erstattung und Übertragung auf ein anderes Konto gleich. Eine Kündigung und ein kurz leerer Stand rund um eine Verlängerung lösen nichts auf, ebenso eine Zeit, in der RevenueCat nicht erreichbar ist.
- Geprüft wird das bei jeder Marke des Zahlers, und jede gespeicherte Antwort von RevenueCat setzt eine. Endet das Abo nur durch die Zeit, endet die [Auskunft](#auskunft) der Mitglieder nach `RenewalTolerance` sofort, die Auflösung folgt mit der nächsten Antwort, spätestens aus dem [Abgleich mit RevenueCat](#abgleich-mit-revenuecat).
- Annahme, noch nicht in der Sandbox geprüft: Ein aktives Abo wechselt nie das Konto ([#281](https://github.com/Murmli/MurmliV2/issues/281)). Wechselt es doch, löst das die Abo-Teilung auf, und das neue Konto muss neu einladen. Dieser Punkt entfällt mit der Prüfung.
- `SharedSubscriptionCleanupContributor` entfernt Einladungen im [Aufräum-Lauf](sync.md#beiträge-der-datentypen), wie die zu Listen `Sync:Membership:EndedInvitationRetention` nach ihrem Ablauf, zurückgezogene auch erst dann. Wartende Beitritte nach ihrem Ablauf setzt er auf `expired` und loggt sie, beendete entfernt er `Sync:Retention` plus `Sync:Cleanup:SafetyMargin` nach ihrem Ende, also so lange, wie der Server Ergebnisse von Vorgängen aufbewahrt. Angebote entfernt er ebenso lange nach ihrem Ablauf, auch beantwortete.
- Die [Kontolöschung](authentication.md#konto-löschen) beendet den Anteil des Kontos als ersten Schritt nach der Markierung (`EndForDeletionAsync`): Seine Beitritte verschwinden, seine Mitgliedschaft endet wie bei einem Austritt, die Abo-Teilung eines Zahlers wird aufgelöst, und die Angebote von ihm und an es gehen damit. Beitritte anderer Personen zu ihr bleiben ohne Verweis auf sie stehen.
- Name der Abo-Teilung ist immer der aktuelle Anzeigename des Zahlers, gespeichert ist er hier nicht.
- Anbieten (`SharedSubscriptionOffers`) kann eine Liste nur ihr Besitzer, solange er teilen darf ([Kontostatus](sync.md#kontostatus)) und zu einer Abo-Teilung gehört, der Zahler wie ein Mitglied. Es entsteht ein Angebot je Person, die der Liste noch nicht angehört. Es ersetzt alle älteren der Liste samt den Antworten darauf, gilt `SharedSubscriptionInvitationLifetime` und erreicht niemanden, der erst danach beitritt.
- Annehmen ist ein Beitritt zur Liste mit einer anderen Zulassung statt der Einladung ([sync.md](sync.md#beitritt)), alle Grenzen gelten unverändert. Verhindert eine den Beitritt, bleibt das Angebot offen. Wer annimmt, kommt so in die Liste, wie es ein Link bewirkt, und bleibt darin, auch wenn die Abo-Teilung endet.
- Ein Angebot endet mit der Liste und mit der Mitgliedschaft beider Personen in der Abo-Teilung (Fremdschlüssel mit `ON DELETE CASCADE`). Außerdem löscht der Kern des Abgleichs alle Angebote einer Liste, wenn ihr Besitz wechselt oder ihr Besitzer das Teilen beendet, und die an eine Person, wenn er sie aus der Liste entfernt, jeweils in derselben Transaktion ([sync.md](sync.md#ende-einer-mitgliedschaft)): Sonst käme jemand mit einem alten Angebot in eine Liste, die ihm ihr Besitzer nicht mehr gibt.
- Der Empfänger erfährt ein Angebot nur über seinen eigenen Stand ([api.md](api.md#abo-teilung)), nicht über den Abgleich. Ein Angebot ändert nichts an der Liste und setzt keine Marke für den Kontostatus.
- Vorschau und eigener Stand lesen ohne Sperre und prüfen deshalb zuletzt noch einmal: die Vorschau für ein Konto, das weder dazugehört noch wartet, ob es die Einladung noch gibt und sie nicht zurückgezogen ist, der eigene Stand nach dem Namen jeder angebotenen Liste, ob es die Liste noch gibt (`SyncMembership.ReadScopeLabelAsync`). Sonst erschiene eine eben zurückgezogene Einladung als gültig oder ein Angebot ohne Listennamen ([#476](https://github.com/Murmli/MurmliV2/issues/476)).

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Alle Standards in einem JSON-Objekt | GitHub maskiert jedes Vorkommen eines Secrets, kurze Werte wie Zahlen oder `true` machten die Logs unlesbar. Eine neue Einstellung, auch je Produkt, braucht keine Änderung an Workflow und AppHost. Verworfen: ein Secret je Einstellung. |
| Anlegen beim Start statt in der Migration | Die Standards unterscheiden sich je Umgebung, und `HasData` schriebe sie ins öffentliche Repo. |
| Lesen über den Context des Aufrufers | Eine zweite Verbindung innerhalb einer Transaktion kann den Pool blockieren, wenn alle Verbindungen auf eine weitere warten. |
| Haltedauer in Echtzeit (`Stopwatch`), nicht über den `TimeProvider` | Sie ist eine Zeitgrenze des Betriebs, wie die des Abgleichs. |
| Gleichzeitiges Laden ohne Sperre | Schlimmstenfalls lesen mehrere Anfragen dieselbe kleine Tabelle. Der Zeitstempel stammt von vor der Abfrage, so hält kein Stand länger als die Haltedauer, egal welcher zuletzt gespeichert wird. |
| Gleichzeitige Änderungen einer Einstellung am Wert selbst erkannt (`IsConcurrencyToken` auf `value`) | Er ist genau das, was die Person gesehen und bestätigt hat, und ein `UPDATE` per SQL fällt ebenso auf. Kehrt der Wert zwischendurch zum gesehenen zurück, gilt die Änderung, denn die Person hat über genau diesen entschieden. Verworfen: `xmin` (der Admin-Bereich müsste einen Wert mitführen, der nichts bedeutet, und auch ein `UPDATE` auf denselben Wert führte zur Ablehnung). |
| Eigene Tabelle für das Protokoll der Einstellungen | Jeder Fachbereich behält sein Protokoll im eigenen Schema und mit den Typen seiner Werte, gemeinsam sind nur die Regeln und die Anzeige im Admin-Bereich, auch zusammen im [gemeinsamen Protokoll](api.md#gemeinsames-protokoll). Verworfen: eine Tabelle für alle Änderungen des Admin-Bereichs. Andere Werte als ein einzelner Text stünden darin als JSON, und eine ältere Revision könnte die Kennung eines neuen Bereichs nicht lesen. |
| Protokoll nur per Konvention unveränderlich | Wie die Buchungen, und schreiben kann daran vorbei nur, wer Zugriff auf die Datenbank hat. Verworfen: ein Trigger (er müsste das `SET NULL` der Kontolöschung durchlassen, wäre das erste eigene SQL in den Migrationen und ginge bei deren Squash verloren) und entzogene Rechte (der einen Rolle der API gehören die Tabellen). |
| Kontostand nicht gespeichert, sondern aus den Chargen berechnet | Eine Charge verfällt ohne Schreibvorgang, ein gespeicherter Kontostand wäre ab ihrem Verfallsdatum falsch. Die Zeile in `billing.balances` ist der Sperrpunkt und enthält ihn nicht. |
| Marke am Kontostand statt eines Aufrufs nach dem Commit | Sie geht mit der Buchung hinaus und kann nicht verloren gehen, und kein Aufrufer von `CreditLedger` muss an den Kontostatus denken. Verworfen: Schreiben des Kontostatus in der Einheit am Kontostand (Sperren von Kontostand und Bereich in einer Transaktion), ein Aufruf nach jeder Buchung (ein Absturz dazwischen verlöre ihn), `pg_notify` (geht verloren, wenn niemand zuhört, die Marke bräuchte es trotzdem) und eine eigene Tabelle (eine offene Marke je Konto genügt, der Dienst liest ohnehin den Stand von jetzt). |
| Eine Buchung je Vorgang mit Zeilen je Charge | Die ID des Vorgangs bleibt je Konto eindeutig, und trotzdem gehört jede abgebuchte Menge zu genau einer Charge. Verworfen: eine Buchung je Charge (ein Vorgang hätte mehrere Buchungen unter einer ID). |
| Chargen und Buchungen hängen an `billing.balances`, nicht direkt an `identity.users` | Eine Einheit hält die Sperre ihrer Zeile in `billing.balances`. Hinge ein Insert an `identity.users`, bräuchte er dort `FOR KEY SHARE`, während eine gleichzeitige Kontolöschung diese Zeile hält und per `ON DELETE CASCADE` auf `billing.balances` wartet: ein Deadlock. |
| Der Start eines Auftrags läuft in der Transaktion seiner Abbuchung | Mit zwei Transaktionen hinterließe ein Absturz dazwischen einen Auftrag, von dem niemand weiß, ob er bezahlt ist, und eine angehaltene Instanz könnte abbuchen, nachdem eine andere den Auftrag schon aufgegeben hat. |
| Die Id des Auftrags ist die Id seiner Abbuchung | Die Rückbuchung findet die Abbuchung über den Primärschlüssel und erfährt von ihr Konto, Menge und Art der Aktion. Nichts, was der Aufrufer übergibt, kann nach einem geänderten Preis oder einem anderen Zahler falsch sein. |
| Die Freigabe bucht in ihrer eigenen Transaktion | Mitgliedschaft und Buchung gelten so immer zusammen, auch nach einem unklaren Commit. Verworfen: eine zweite Einheit nach der Freigabe (bricht der Prozess dazwischen ab, fehlt die Buchung für immer) und eine Buchung beim nächsten Zugriff. |
| Anteile nach den Chargen, nicht nach dem Zeitpunkt der Buchungen | Eine Rückbuchung geht in die Chargen ihres Auftrags zurück, auch nach einem Wechsel des Zeitraums: Nach dem Zeitpunkt gerechnet, entstünde ein Verbrauch unter 0. Verworfen: gespeicherte Summen je Person, denn sie müssten jede Buchung, jeden Wechsel und jede Löschung mitmachen. |
| Wer bezahlt, entscheidet `CreditLedger`, nicht der Aufrufer | Nur dort liegen Mitgliedschaft und Kontostand in einer Transaktion. Verworfen: der Zahler aus der Suche des Aufrufers. Zwischen Suche und Abbuchung kann die Mitgliedschaft enden, dann bezahlte ein früherer Zahler. |
| Die Zeile des Mitglieds mit `FOR KEY SHARE` gesperrt | Sie steht nur dem Löschen der Zeile im Weg, nicht den Aufträgen der anderen. Verworfen: die Zeile der Abo-Teilung sperren (jeder Auftrag wartete auf jede Einladung und Freigabe, geschützt wäre nicht mehr). |
| `NotCovered` auch, wenn das Konto gerade Mitglied geworden ist | Der Aufrufer sucht ohnehin erneut und findet den neuen Zahler. Verworfen: ein eigenes Ergebnis, das für den einzigen Aufrufer dasselbe hieße. |
| Das auslösende Konto steht an jeder Abbuchung und Rückbuchung | Verworfen: es aus dem Auftrag zu lesen, dessen Zeile mit dem Ergebnis verschwindet. Leer heißt nur „gelöscht“: Ob ein anderes Konto gerade Mitglied ist, sagen allein die Mitglieder der [Abo-Teilung](#abo-teilung). |
| `ordering_account_id` und `author_account_id` hängen an `billing.balances` mit `ON DELETE SET NULL` | Nach der Löschung führt nichts mehr zum Konto, Buchung und Korrektur bleiben. Verworfen: ein Fremdschlüssel auf `identity.users` (dieselbe verkehrte Reihenfolge der Sperren wie bei Chargen und Buchungen). |
| Begründung einer Korrektur und Konto, das korrigiert hat, in einer eigenen Tabelle | Verlauf und Kontostand der App lesen nur Buchungen und Chargen, so gerät beides nie versehentlich in ihre Antworten. Verworfen: Spalten an `billing.bookings` (leer bei jeder anderen Art, und sie stünden in derselben Zeile, aus der die App ihren Verlauf bekommt) und `ordering_account_id` für das Konto, das korrigiert hat (es nennt, wer einen Auftrag ausgelöst hat, danach richten sich Verlauf, Übersicht des Zahlers, [Nutzung der KI je Konto](ai.md#nutzung-je-konto) und Metrik). |
| Eine Art für Gutschrift und Abzug | Die Richtung steht schon im Vorzeichen des Betrags. Verworfen: zwei Arten, die dasselbe ein zweites Mal sagen und sich widersprechen könnten. |
| Die Rückbuchung ist eine eigene Einheit ohne Callback | Anders als der Start muss sie mit nichts zusammen geschehen: Ihr Vorgang ist eindeutig, eine Wiederholung ändert nichts. Verworfen: ein zweiter Callback, der den Auftrag in derselben Transaktion beendet. |
| Die Rückbuchung erkennt man am Vorgang, nicht an einer eigenen Spalte | `reversal:…` und `expiry:…:…` nennen den Auftrag, und der eindeutige Index auf dem Vorgang lässt beide nur einmal zu. |
| Anlass des erneuten Verfalls aus der ersten Buchung zum Zeitpunkt `expired_at` | Verworfen: eine Spalte an der Charge. Falsch wäre der Anlass nur, wenn zwei Verfälle eines Kontos mit verschiedenen Anlässen in dieselbe Millisekunde fallen. |
| Eigene Einheit statt der Helfer des Sync-Kerns | Sie sind `internal`, und die Bibliothek kennt den Kern nicht. Die wenigen Zeilen stehen deshalb in `CreditLedger.ExecuteUnitAsync`. |
| Abo-Stand, Sperre nach einer Erstattung und Buchungen in einer Transaktion | Eine gespeicherte, aber nicht gebuchte Erstattung käme nie wieder ans Licht. Verworfen: zwei Schritte mit einem Merker für offene Buchungen (eine Tabelle mehr und ein Nachholen nach Abstürzen). |
| Gebucht wird nach dem ganzen gespeicherten Stand, nicht nach dem Ereignis oder der Änderung | Auslöser fehlen, kommen verspätet oder doppelt, und nicht jeder Anlass zu buchen bringt einen neuen Zeitraum mit, etwa ein Abo, das auf ein anderes Konto übergeht. Verworfen: nur beim ersten Erscheinen eines bezahlten Zeitraums buchen. |
| Ein Zeitraum bringt sein Kontingent nur einmal über alle bestehenden Konten, nicht je Konto | Die Doku von RevenueCat widerspricht sich, ob ein laufendes Abo auf ein anderes Konto übergehen kann. Je Konto gäbe es für eine Zahlung dann ein zweites volles Kontingent. Den Vorgang `quota:…` prüft der Index nur je Konto, deshalb ein eigener Index auf `billing.lots`. |
| Kontingent nur, solange der bezahlte Zeitraum läuft | Für einen vergangenen verfiele es sofort wieder. |
| Welche Produkte es gibt, steht nur in der Konfiguration, ein fehlendes ist kein Fehler beim Start | Die Ids unterscheiden sich je Projekt und Store und gehören nicht ins Repo, und eine API ohne Produkt soll starten. Verworfen: eine feste Liste im Code. |
| Keine eigene Tabelle der gutgeschriebenen Zeiträume | Die Charge selbst hält fest, dass der Zeitraum sein Kontingent bekommen hat. |
| Die App bekommt Kontingent und Zeitraum aus der Charge, nicht aus dem Abo-Stand | Verworfen: das Ende aus `billing.subscriptions`. Vor der gemeldeten Verlängerung, im Zahlungsaufschub und bei einem Produkt ohne Kontingent zeigte es einen Zeitraum, zu dem es keine Credits gibt. |
| Eine Zeile je Abo und Konto | Nach einer Übertragung schreibt so keine Einheit in Zeilen eines anderen Kontos, und beide Konten melden ihre Änderung. Verworfen: die Id des Abos allein als Schlüssel (die Zeile zöge um, und beide Kontostände müssten gesperrt sein). |
| Bezahlter Zeitraum in eigenen Spalten | Google Play zeigt ein Abo nach einem unbezahlten Ende noch eine Weile als `active`, und RevenueCat kann das Ende während des Zahlungsaufschubs verschieben. Nur der getrennte Zeitraum unterscheidet eine Erstattung vom Ende des Aufschubs und eine Verlängerung von einem unbezahlten Zeitraum. |
| Erstattung erst, wenn der bezahlte Zeitraum noch mehr als eine Minute läuft | Eine nachgehende Uhr machte sonst aus einem regulären Ende eine Erstattung, und ein Verfall lässt sich nicht zurücknehmen. |
| Nach einer Erstattung zählt nur ein später bezahlter Zeitraum | Kann der Store die Verlängerung nicht abbuchen, zeigt er den nächsten Zeitraum im Aufschub mit Zugang. Verworfen: nach dem Beginn des gezeigten Zeitraums urteilen (das Abo wäre ohne Zahlung wieder aktiv). |
| Ein nicht mehr geführtes Abo ist keine Erstattung, und seine Zeile bleibt | Es kann auf ein anderes Konto übergegangen sein oder wiederkommen. „Rund um sein Ende“ beginnt eine Minute vorher: Mit einer nachgehenden Uhr käme die Antwort sonst vor dem Ende an, und die Toleranz ginge verloren. |
| Zahlungsaufschub mit vergangenem Ende gilt ohne Ende als aktiv | RevenueCat dokumentiert nicht, ob es das Ende im Aufschub verschiebt. Sonst endete das Abo nach der Toleranz, obwohl der Store weiter Zugang gibt. |
| Reihenfolge der Antworten nach der Zeit vor der Anfrage | Verworfen: Nummern aus der Datenbank. Sie helfen nur bei Instanzen mit verschiedenen Uhren. Dort fragt der Auslöser stattdessen erneut, wenn die gespeicherte Zeit in der Zukunft liegt. Auf irgendeine spätere Anfrage ist kein Verlass: Nicht jedes Konto fragt der Abgleich noch einmal ab, und eine Erstattung ist nur während des bezahlten Zeitraums erkennbar. Hingenommen ist der seltene Rest, eine Antwort, die länger braucht, als die Uhren auseinanderliegen. |
| „Kein Kunde“ nur nach einer Suche, die mit 200 antwortet | Mit einer falschen Projekt-ID antwortet RevenueCat überall mit 404, und jeder Abo-Stand würde leer. Am echten RevenueCat geprüft (2026-12-22): Die Suche nach einer unbekannten ID antwortet mit 200 und einer leeren Liste. |
| Treffer der Suche mit der ID eines anderen Kontos zählen nicht | Teilen sich zwei Konten einen Kunden, übernähme sonst das eine den Stand des anderen. |
| Unerwartete Exceptions je Ereignis und je Konto abgefangen | Eine Antwort, die bei jedem Versuch scheitert (etwa ein Datum außerhalb des Bereichs), hielte sonst alle übrigen auf. Nach einer Übertragung kann RevenueCat für das alte Konto stundenlang mit 423 antworten, das neue wartet nicht darauf. |
| Abgleich auf einer Instanz, über eine Tabelle mit einer Zeile | Die Fälligkeit ist zugleich die Lease und begrenzt die Aufrufe: höchstens 100 Konten je Minute, ein eigenes Limit braucht es nicht. Verworfen: ein geplanter Zeitpunkt je Konto. |
| Wachsende Abstände nach dem Ende eines Zeitraums, ohne eigene Spalte | Der Zeitpunkt der letzten Anfrage und das Ende reichen zum Rechnen. Verworfen: nur im festen Abstand fragen (eine früh abgebuchte Verlängerung käme bis zu `RevenueCat:ReconciliationInterval` zu spät), abgelaufene Abos nie mehr fragen (eine nach einer Erstattung bezahlte Verlängerung ohne Ereignis bliebe für immer ohne Zugang) oder immer. |
| Aufrufe an RevenueCat ohne Spans und ohne Logs des `HttpClient` | Der Pfad enthält die Konto-ID, sie steht nur in Logs ([telemetry.md](telemetry.md#entscheidungen)). |
| Löschvermerk für RevenueCat vor dem Aufruf und mit einer Anweisung aus dem Abo-Stand | Nach dem Aufruf ginge er bei einem Absturz dazwischen verloren, und der Store kann das Abo sofort verlängern. `INSERT … SELECT` aus `billing.subscriptions` ist zugleich die Regel „nur mit Abo-Stand“: Ab der Markierung „wird gelöscht“ kommt kein Abo mehr dazu ([Sperre](#sperre)). |
| Erneut gelöscht wird nur mit Löschvermerk | Verworfen: jede unbekannte Konto-ID als die eines gelöschten Kontos behandeln. Nach dem Einspielen einer älteren Sicherung löschte das Backend sonst Kunden von Konten, die es nur nicht mehr kennt. |
| Der Verlauf bucht einen fälligen Verfall, bevor er liest | Verworfen: ihn nur in der Abfrage zu berechnen. Die Regeln des Verfalls stünden dann an einer zweiten Stelle, und die Zeile bekäme die Id, nach der die Seiten geordnet sind, erst mit der späteren Buchung. |
| Alle Buchungen eines Kontos im [Admin-Bereich](#lesen-für-den-admin-bereich), nur für ein einzelnes, gezielt geöffnetes Konto | Entscheidung von Manu (2027-01-01): Fehlen jemandem Credits, muss nachvollziehbar sein, wie der Kontostand zustande kam. Nur dafür ist aufgehoben, dass die API dort zu einem Konto nicht mehr nennt als die Zahl seiner Aufträge an die KI ([#495](https://github.com/Murmli/MurmliV2/issues/495)) und die Mengen seiner Korrekturen ([#328](https://github.com/Murmli/MurmliV2/issues/328)). Eine Auswertung über mehrere Konten gibt es bewusst nicht. |
| Abo-Teilung als eigene Zeile, der Zahler zugleich mit einer Zeile unter den Mitgliedern | Eine Zeile zum Sperren und zum Löschen, und ein eindeutiger Index auf dem Konto hält fest, dass jedes zu höchstens einer gehört. Verworfen: Zahler oder Rolle am Konto speichern (eine zweite Wahrheit neben dem Abo-Stand). |
| Die erste Einladung eröffnet die Abo-Teilung | Ohne den Wunsch zu teilen gibt es nichts zu speichern. Verworfen: sie mit dem Abo anlegen (ein Anlass im Abo-Stand für etwas, das die meisten nie nutzen). |
| Ein Beitritt je Person und Abo-Teilung mit einer Zeit `ends_at` | Der Ablauf braucht keinen Zeitplan, und dieselbe Spalte trägt danach die Aufbewahrung. Verworfen: ein Verlauf aller Anfragen (niemand fragt danach). |
| Das Abo des Zahlers in einer eigenen Unterabfrage der Auskunft | Beide Unterabfragen lesen nur über Indizes. Verworfen: eine Abfrage mit `OR` über das eigene Konto und das des Zahlers. Sie liest jedes Mal alle Abos (gemessen am 2026-12-23 mit 4.000 Abos: 83 Seiten statt 11), nicht erneut versuchen. |
| Abo-Teilung und Mitglieder folgen der Marke des Zahlers | Meldung der App, Ereignis, Abgleich und Abfrage im Admin-Bereich münden alle in eine gespeicherte Antwort von RevenueCat, und jede setzt die Marke: Kein Auslöser muss an die Abo-Teilung denken. Für ein Konto, das für niemanden zahlt, ist es eine Suche über einen Index. Verworfen: ein eigener Dienst oder eine regelmäßige Suche nach geendeten Abos (ein zweiter Zeitplan) und ein Aufruf je Auslöser. |
| Das Ende des Abos nach der letzten Antwort von RevenueCat, nicht nach der eigenen Uhr | Die Auflösung ist endgültig, die Rechte der Mitglieder enden ohnehin nach der Zeit. Verworfen: der Vergleich mit der eigenen Uhr. Ist RevenueCat rund um eine Verlängerung nicht erreichbar, löste er eine bezahlte Abo-Teilung auf. |
| Die Auflösung löscht die Zeile | Verworfen: ein Zustand „aufgelöst“ an der Abo-Teilung (jede Abfrage bräuchte einen Filter, und von ihm führte ein Weg zu einem gelöschten Zahler). |
| Der Beitritt kennt seine Einladung nicht | Er überlebt sie. Verworfen: ein Fremdschlüssel auf die Einladung (ihr Entfernen nähme den Beitritt mit). |
| Eine Zeile je angebotener Liste und Person, an beide Mitgliedschaften gebunden | Liste und Person benennen ein Angebot vollständig, und jedes Ende einer Mitgliedschaft nimmt es ohne eigenen Code mit. Verworfen: eine eigene Id und ein Verlauf der Angebote (niemand fragt danach). |
| Entfernen aus den Listen des Zahlers je Liste in einer eigenen Transaktion | Jede Liste hat ihre eigene Sperre und Meldung wie bei jedem Entfernen. Verworfen: alles in einer Transaktion (sie hielte die Sperren aller Listen zugleich und bräuchte dafür eine Reihenfolge) und die Mitgliedschaft zuerst beenden (nach einem Abbruch wüsste niemand mehr, wen die Wiederholung aus den Listen entfernen soll). |
| Angebote nur im eigenen Stand der Abo-Teilung | Verworfen: ein abgeglichener Datentyp. Für befristete Angebote bräuchte er einen Speicher in der App, und Annehmen und Ablehnen brauchen ohnehin das Netz. |
| Annehmen als Beitritt des Kerns mit einer Zulassung des Aufrufers | Grenzen, Sperren, neue Version und Meldung an die Geräte stehen nur einmal, im Kern. |
