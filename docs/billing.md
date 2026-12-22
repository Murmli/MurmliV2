# Abo und Credits

Mengen, Preise, Dauern und Regeln zu Abo und Credits führt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) (privat), sie stehen nie in diesem Repo.

## Aufbau

`Murmli.Backend.Billing` ist die Bibliothek des Fachbereichs (ohne ASP.NET Core). `AddApi()` registriert sie mit `AddBilling()`, sie nutzt `Murmli.Backend.Data` und kennt den Sync-Kern nicht. Bisher hält sie nur die Einstellungen ([#274](https://github.com/Murmli/MurmliV2/issues/274)), kein Endpunkt liest sie. Dieser Satz entfällt, sobald das Startguthaben aus [#275](https://github.com/Murmli/MurmliV2/issues/275) gebaut ist.

## Einstellungen

Die Werte liegen in der Tabelle `billing.settings`, ein Eintrag je Einstellung: `name` (Primärschlüssel) und `value`, beide `text`. Maßgeblich ist immer die Tabelle, so ändert ein Mensch einen Wert ohne Deployment und ohne Neustart. Der Standard aus der Konfiguration dient nur zum Anlegen fehlender Einträge und als Rückfall.

| Name | Erlaubt | Bedeutung |
| --- | --- | --- |
| `StartingCredits` | ganze Zahl von 0 bis 1.000.000 | Startguthaben eines Kontos in Credits |

Die Definitionen stehen in `BillingSettings` (`Settings/BillingSettings.cs`): Name, Typ und erlaubter Bereich. Der Name ist in der Tabelle und im Standard derselbe, Groß- und Kleinschreibung zählt. Zahlen stehen ohne Tausendertrennzeichen, unabhängig von der Sprache des Servers.

### Standards

`Billing:Defaults` enthält die Standards aller Einstellungen als ein JSON-Objekt, etwa `{"StartingCredits": 123}` (erfundener Wert). Ein Wert ist Text, Zahl oder Boolean.

| Umgebung | Woher |
| --- | --- |
| Dev | GitHub-Secret `BILLING_DEFAULTS` im Environment `development`, weitergereicht über den AppHost-Parameter `billing-defaults` ([azure.md](azure.md#secret-parameter)) |
| lokal | `Parameters:billing-defaults` in `appsettings.Development.json` des AppHost, erfundene Werte, nichts einzurichten; auch die Tests, die den AppHost starten, nutzen sie |
| Tests der API, Lasttests und Simulationsumgebung | erfundene Werte in `ApiHost.BillingDefaults`, einzelne Tests überschreiben sie je Einstellung (`BillingDefaultsJson.With`) |

Die API startet nicht (`BillingOptionsValidator`, `ValidateOnStart`), wenn `Billing:Defaults` fehlt oder kein JSON-Objekt ist, einen Namen doppelt nennt, einen verschachtelten Wert oder `null` enthält oder wenn der Standard einer bekannten Einstellung fehlt, sich nicht lesen lässt oder außerhalb des erlaubten Bereichs liegt. Die Meldung nennt den Schlüssel und den Namen der Einstellung, nie einen Wert. Namen, die der Code nicht kennt, übergeht die API: Der Standard einer neuen Einstellung steht schon in der Konfiguration, bevor die Version deployt wird, die sie bringt.

### Anlegen beim Start

`BillingSettingsSeeder` legt bei jedem Start für jede bekannte Einstellung ohne Eintrag einen mit dem Standard an, nach der Migration und der Prüfung der Standards und vor der ersten Anfrage. Bestehende Einträge überschreibt er nie, auch nicht nach einer Änderung des Standards. Starten mehrere Instanzen zugleich, entsteht jeder Eintrag nur einmal (`ON CONFLICT DO NOTHING`, [database.md](database.md#abo-und-credits)). Scheitert das Anlegen auch nach den Retries, startet die API nicht.

### Lesen

- `BillingSettingsReader.GetAsync(BillingSettings.StartingCredits, cancellationToken)` ist der einzige Weg zu einem Wert, nie `Billing:Defaults` direkt.
- Der Reader liest die ganze Tabelle über den `MurmliDbContext` des Aufrufers und hält das Ergebnis je Instanz höchstens `Billing:SettingsCacheDuration` lang (Standard 1 Minute, erlaubt 1 Sekunde bis 10 Minuten), gemessen in Echtzeit ab dem Beginn der Abfrage. Eine Änderung wirkt so auf allen Instanzen spätestens nach dieser Dauer.
- Nie in einer Transaktion mit REPEATABLE READ aufrufen: Ihr Schnappschuss kann älter sein als die Haltedauer, und der Stand gilt danach für die ganze Instanz.

### Ungültige Einträge

Der Reader prüft alle Einträge bei jedem Laden. Beide Fehler nennen die Einstellung unter `SettingName`, nie ihren Wert ([telemetry.md](telemetry.md#abo-und-credits)):

- Fehlt der Eintrag einer bekannten Einstellung, lässt er sich nicht lesen oder liegt er außerhalb des erlaubten Bereichs, gilt der Standard (`BillingSettingInvalid`).
- Ein Eintrag, dessen Name nicht in `Billing:Defaults` steht, gilt nicht, denn für ihn gäbe es keinen Rückfall (`BillingSettingWithoutDefault`). Ein Mensch ergänzt den Standard oder löscht den Eintrag. Bringt ein Deploy eine neue Einstellung samt Standard, kann die alte Revision den Fehler bis zu ihrem Ende loggen, weil sie den neuen Standard nicht kennt.

### Einen Wert ändern

Nur ein Mensch ändert Werte, Agents nie.

1. In der Datenbank `murmli` der Umgebung den Eintrag ändern (erfundener Wert) und prüfen, dass genau eine Zeile betroffen ist:

   ```sql
   UPDATE billing.settings SET value = '123' WHERE name = 'StartingCredits';
   ```

2. Nach Ablauf der Haltedauer im Log prüfen, dass `BillingSettingInvalid` für die Einstellung ausbleibt. Das Log entsteht erst, wenn eine Anfrage die Einstellungen lädt.
3. Den Wert in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) nachtragen.
4. Den Standard der Umgebung anpassen, in Dev das GitHub-Secret `BILLING_DEFAULTS`. GitHub zeigt ein Secret nicht an, deshalb immer das ganze JSON-Objekt mit allen Einstellungen neu setzen.

### Neue Einstellung

1. Definition in `BillingSettings` samt Aufnahme in `All`.
2. Erfundener Standard in `appsettings.Development.json` des AppHost und in `ApiHost.BillingDefaults`.
3. Zeile in der Tabelle unter [Einstellungen](#einstellungen).
4. Vor dem Merge trägt ein Mensch den Startwert in [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) und in den Standard jeder Umgebung ein, in Dev in das GitHub-Secret `BILLING_DEFAULTS`. Ohne ihn startet die neue Revision nicht, und fehlt das Secret ganz, bricht `deploy-backend.yml` vorher ab. Das gilt auch für `StartingCredits` vor dem ersten Deploy.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Alle Standards in einem JSON-Objekt | GitHub maskiert jedes Vorkommen eines Secrets, kurze Werte wie Zahlen oder `true` machten die Logs unlesbar. Eine neue Einstellung, auch je Produkt, braucht keine Änderung an Workflow und AppHost. Verworfen: ein Secret je Einstellung. |
| Anlegen beim Start statt in der Migration | Die Standards unterscheiden sich je Umgebung, und `HasData` schriebe sie ins öffentliche Repo. |
| Lesen über den Context des Aufrufers | Eine zweite Verbindung innerhalb einer Transaktion kann den Pool blockieren, wenn alle Verbindungen auf eine weitere warten. |
| Haltedauer in Echtzeit (`Stopwatch`), nicht über den `TimeProvider` | Sie ist eine Zeitgrenze des Betriebs, wie die des Abgleichs. |
| Gleichzeitiges Laden ohne Sperre | Schlimmstenfalls lesen mehrere Anfragen dieselbe kleine Tabelle. Der Zeitstempel stammt von vor der Abfrage, so hält kein Stand länger als die Haltedauer, egal welcher zuletzt gespeichert wird. |
