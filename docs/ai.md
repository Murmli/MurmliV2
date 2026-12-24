# KI

Das Backend nutzt einen KI-Anbieter, bisher nur für das Bereinigen der Einkaufsliste ([#276](https://github.com/Murmli/MurmliV2/issues/276)). Welches Modell es nutzt, Kosten, Limits und die Zugänge stehen nie in diesem Repo.

## Aufbau

`Murmli.Backend.Ai` ist die Bibliothek des Fachbereichs (ohne ASP.NET Core). `AddApi()` registriert sie mit `AddAi()` und gibt ihr den Katalog der Einkaufsliste mit (`RefinementCatalog`), sie nutzt `Murmli.Backend.Data` und schreibt nur über den Sync-Kern.

- `ItemRefinements`: das [Bereinigen](#bereinigen). Öffentlich sind nur `ItemRefinementRunner` mit `RunAsync`, das alle fälligen Einträge bearbeitet und dann endet, und `RefinementCatalog`, den die API an `AddAi()` übergibt.
- `Providers`: die [Anbindung an den KI-Anbieter](#anbindung-an-den-ki-anbieter) hinter `IAiProvider`, einer Methode mit drei Ausgängen: beantwortet, unbrauchbar, technischer Fehler.
- `ItemRefinementService` in der API ist der Hintergrunddienst, der den Runner startet ([Verarbeitung im Hintergrund](#verarbeitung-im-hintergrund)).

Die App spricht nie mit der KI. Einen Endpunkt, der die KI erreicht oder das Bereinigen auslöst, gibt es nicht, und keine Anfrage des Abgleichs wartet auf sie.

## Bereinigen

Aus einem rohen Eintrag der Einkaufsliste macht die KI einen oder mehrere Artikel, aus „Bananen, Brot und Tomaten“ etwa drei. Roh ist ein Eintrag, solange er `aiPending` trägt; woran der Server ihn erkennt und wann er die Markierung setzt und zurücknimmt, steht in [sync.md](sync.md#rohe-einträge).

- Bereinigt wird jeder rohe Eintrag, der nicht abgehakt ist, der älteste nach Ankunft am Server zuerst, ohne Höchstalter. Ein abgehakter bleibt roh und wird bereinigt, sobald jemand ihn zurückholt.
- Die Kennung der Aktionsart ist `refineShoppingListItem` (derzeit nur der Name des Spans). Ein Auftrag ist ein Eintrag, gleich wie viele Artikel daraus werden.
- Noch nicht gebaut: Deckung, Abbuchung, Rückbuchung und Nachholen nach den Regeln aus [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23). Bis dahin bereinigt das Backend jeden rohen Eintrag ohne Abbuchung. Der Punkt entfällt mit [#277](https://github.com/Murmli/MurmliV2/issues/277).
- Liegt die Zeit von Name, Menge und Einheit oder Kategorie nach der Uhr des Servers (die Uhr des Geräts geht vor), wartet der Eintrag, bis der Server sie erreicht: Das Ergebnis verlöre sonst gegen die eigenen Werte des Eintrags.
- Ist das Konto, das den Eintrag angelegt hat, gelöscht oder zum Löschen markiert, ruft das Backend die KI nicht auf: Der Text bleibt, die Markierung geht.

### Eingabe und Format

An den KI-Anbieter gehen der eingegebene Text und die Sprache des Eintrags. Er antwortet nach einem JSON-Schema mit einer Liste von Artikeln, je Artikel genau diese Felder:

| Feld | Wert |
| --- | --- |
| `name` | Text, das Backend entfernt Leerzeichen am Rand |
| `quantity` | Zahl oder `null` |
| `unit` | Einheit aus dem Katalog oder `null`, andere Groß- und Kleinschreibung gleicht das Backend an |
| `category` | Kategorie aus dem Katalog, ebenso |

Die KI rechnet keine Einheiten um, und das Backend führt keinen Artikel mit einem vorhandenen zusammen. Prüfen lässt das Backend jeden Artikel vom Kern (`SyncServerWriter.IsValid`), mit denselben Grenzen wie jedes Kommando ([sync.md](sync.md#einkaufsliste)).

### Ausgänge

| Ausgang | Wann | Folge |
| --- | --- | --- |
| geschrieben | alle Artikel sind gültig und haben Platz auf der Liste | [Ergebnis schreiben](#ergebnis-schreiben) |
| unbrauchbar | kein Artikel, ein Wert, den der Datentyp nicht annimmt, ein unlesbares oder abgeschnittenes Ergebnis, eine vom Anbieter abgelehnte Eingabe oder nicht genug Platz auf der Liste für alle Artikel | der Eintrag bleibt, wie er eingegeben wurde, die Markierung geht, kein neuer Versuch; das gilt auch für einen inzwischen abgehakten |
| verworfen | die KI hat geliefert, aber der Eintrag ist beim Schreiben abgehakt, gelöscht oder von Hand geändert | nichts wird geschrieben; ein abgehakter bleibt roh und wird bereinigt, sobald er zurückgeholt ist |
| technischer Fehler | der Aufruf bringt keine Antwort auf die Eingabe: Anbieter oder Netz nicht erreichbar, Störung oder Überlastung, Zeitüberschreitung, Zugang abgelehnt, kein Schlüssel nutzbar, unerwartete Exception; ebenso ein Schreiben, das der Kern mit `failed` beantwortet, und ein erstes Schreiben mit `rejected` | [Wiederholen](#wiederholen) |

### Wiederholen

- Nach einem technischen Fehler bleibt der Eintrag roh. Das Backend wiederholt höchstens dreimal, 30, 60 und 120 Sekunden nach dem jeweils letzten Fehlversuch. Danach gibt es auf: Der Eintrag bleibt, wie er eingegeben wurde, die Markierung geht, und es ruft die KI für ihn nicht mehr auf.
- Fehlversuche und Zeitpunkt des nächsten stehen in der Datenbank. Ein Neustart setzt das Wiederholen fort, die Zahl beginnt dabei nicht neu.
- Für einen inzwischen abgehakten, gelöschten oder von Hand geänderten Eintrag ruft das Backend die KI nicht mehr auf. Holt jemand einen abgehakten zurück, beginnt die Zahl der Fehlversuche neu.
- Störungen der Datenbank und das Herunterfahren der Instanz zählen nicht als Fehlversuch.
- Ein gespeichertes Ergebnis, dessen Schreiben scheitert, wiederholt das Backend ohne neuen Aufruf. Gibt es auf, bleiben schon geschriebene Artikel stehen.

### Ergebnis schreiben

- Der erste Artikel ersetzt den rohen Eintrag (`setFields` samt `aiPending: false`), mit der Bedingung, dass er noch bereinigt werden darf, geprüft unter der Sperre der Liste. Erst nach `applied` legt das Backend die weiteren Artikel an, mit der Sprache des Eintrags und ohne `freeText`, sie sind also nie roh.
- Geschrieben wird im Namen der Person, die den Eintrag gemacht hat ([Server als Schreiber](sync.md#server-als-schreiber)), auch wenn sie die Liste inzwischen verlassen hat. Nur das Zurücknehmen der Markierung allein läuft ohne Person, „zuletzt geändert von“ bleibt dabei stehen.
- Jeder Artikel ist ein eigenes Kommando in eigener Transaktion. Vor dem ersten speichert das Backend das Ergebnis samt den Kommando-IDs, ein unterbrochenes Schreiben läuft mit denselben IDs weiter, und kein Artikel entsteht doppelt.
- Einen weiteren Artikel, den der Kern ablehnt oder ignoriert (die Liste ist inzwischen voll, das Konto gelöscht), übergeht das Backend mit einer Warnung.
- Hingenommen: Löscht jemand den ersten Artikel oder sein Konto, während weitere noch zu schreiben sind, kommen diese nicht mehr.

### Verarbeitung im Hintergrund

- Jede Instanz der API bearbeitet bis zu 4 Einträge gleichzeitig und sucht alle 5 Sekunden nach fälligen. Die Warteschlange ist die Tabelle der Artikel selbst: Beim Ankommen eines Eintrags entsteht nichts weiter, so geht auch nichts verloren, wenn die API stillsteht oder das Bereinigen abgeschaltet ist.
- `ai.item_refinements` hat eine Zeile je Eintrag, der gerade bearbeitet wird oder auf eine Wiederholung wartet, mit dem Konto, dem Ende der Belegung bzw. dem Zeitpunkt des nächsten Versuchs, der Zahl der Fehlversuche und dem Ergebnis, bis es geschrieben ist. Danach verschwindet sie. Sie geht auch mit dem Eintrag und mit dem Konto ([database.md](database.md#ki)). Wird ein Eintrag abgehakt oder von Hand geändert, während er auf eine Wiederholung wartet, bleibt seine Zeile ohne Wirkung stehen, bis er zurückgeholt und bereinigt oder gelöscht ist oder das Konto geht: Eine Zeile belegt also nicht, dass noch Arbeit aussteht.
- Von mehreren Instanzen bekommt nur eine den Eintrag, sie belegt ihn für 2 Minuten. Endet sie mitten im Aufruf, bearbeitet ihn nach Ablauf der Belegung die nächste, dann mit einem zweiten Aufruf, nie mit einem zweiten Schreiben.
- Wer seine Belegung verloren hat, ändert nichts mehr: Jede Änderung der Zeile prüft das Ende der eigenen Belegung.
- Scheitert der Dienst an der Datenbank, loggt er `ItemRefinementInterrupted`, und die betroffene Schleife pausiert 1 Minute.
- `ItemRefinement:Enabled=false` schaltet den Dienst ab (Standard `true`), `RunAsync` wirkt trotzdem. Rohe Einträge bleiben dann liegen und werden bereinigt, sobald er wieder läuft.
- Bei `aspire run` zeigt die Konsole von `api` die Suche alle 5 Sekunden als SQL-Logs, auch ohne Arbeit. Spans und exportierte Logs entstehen dabei nicht.

## Anbindung an den KI-Anbieter

`AnthropicProvider` nutzt das SDK `Anthropic` mit einem benannten `HttpClient`. Adresse, Schlüssel, Zeitgrenze, Wiederholungen des SDK (aus) und Aufzeichnung der Inhalte setzt der Code ausdrücklich, sonst entschieden Umgebungsvariablen darüber. `ANTHROPIC_CUSTOM_HEADERS` wirkt trotzdem: Das SDK liest die Variable selbst und schickt ihre Header mit jedem Aufruf mit, für die API darf sie nie gesetzt sein. Ein Versuch dauert höchstens 60 Sekunden, gleich wie viele Schlüssel er durchgeht.

### Einstellungen

Beide Werte sind Pflicht, ohne sie startet die API nicht (`ValidateOnStart`). Die Meldung nennt nur den Namen der Einstellung.

| Einstellung | Inhalt | AppHost-Parameter (`secret: true`) |
| --- | --- | --- |
| `Anthropic:ApiKeys` | ein oder mehrere Schlüssel, durch Komma getrennt, in der Reihenfolge der Nutzung, etwa `key-1,key-2` (erfunden) | `anthropic-api-keys` |
| `Anthropic:Model` | Kennung des Modells, etwa `example-model` (erfunden) | `anthropic-model` |

| Umgebung | Woher |
| --- | --- |
| Dev | GitHub-Secrets `ANTHROPIC_API_KEYS` und `ANTHROPIC_MODEL` im Environment `development`, weitergereicht über die AppHost-Parameter ([azure.md](azure.md#secret-parameter)); ein Mensch legt sie an, fehlt eines, bricht der Deploy ab |
| lokal | User-Secrets `Parameters:anthropic-api-keys` und `Parameters:anthropic-model` des AppHost, je Entwickler gesetzt. Für den Start reichen erfundene Werte, jeder Aufruf ist dann ein technischer Fehler. |
| Tests über den AppHost | erfundene Argumente `--Parameters:anthropic-api-keys=…` und `--Parameters:anthropic-model=…`, das Bereinigen ist abgeschaltet |
| Tests der API und Simulationsumgebung | erfundene Werte in `ApiHost`, `AiProviderHttpMessageHandler` ersetzt den Anbieter |
| Lasttests | dieselben erfundenen Werte, das Bereinigen ist abgeschaltet |

Einen Standard gibt es nirgends, auch nicht in `appsettings.Development.json`. Echte Schlüssel und das Modell stehen nie im Repo, auch nicht in Tests, Commits oder Pull Requests.

### Modell wechseln

Ein anderes Modell braucht nur einen neuen Wert von `Anthropic:Model` und einen Neustart, solange es:

1. strukturierte Ausgaben nach einem JSON-Schema liefert (`output_config.format`).
2. die Angabe `effort` annimmt.
3. mit 4096 Tokens für die Ausgabe auskommt. Denkt es vor der Antwort nach, zählt das mit.

Lehnt ein Modell eine dieser Angaben ab, scheitert jeder Aufruf, und das Backend gibt jeden neuen Eintrag nach den Wiederholungen auf (`AiCallRejected` im Log). Deshalb nach jedem Wechsel zuerst in Dev einen Eintrag bereinigen lassen.

### Schlüssel

- Jeder Versuch beginnt mit dem ersten Schlüssel. Lehnt der Anbieter ihn ab (401) oder ist er erschöpft (Guthaben oder Ausgabengrenze), nimmt derselbe Versuch den nächsten und überspringt den abgelehnten 1 Minute lang, im Speicher je Instanz.
- Ist kein Schlüssel nutzbar, ist der Versuch ein technischer Fehler (`AiKeysUnavailable`).
- Ein erschöpftes Guthaben meldet der Anbieter ohne eigenen Code, nur der Anfang der Meldung verrät es (`ExhaustedKeyMessageStarts`). Ändert er den Text, wird daraus ein gewöhnlicher technischer Fehler ohne Wechsel des Schlüssels.
- Logs nennen einen Schlüssel nur mit seiner Position.

### Antworten des Anbieters

| Antwort | Ausgang |
| --- | --- |
| 200, vollständig, mit Text | beantwortet |
| 200 mit abgelehnter Eingabe, abgeschnitten, ohne Text oder außerhalb des Schemas; 413 | unbrauchbar |
| 401, 402, Ausgabengrenze (429 mit eigenem Code), 400 mit einer der bekannten Meldungen zu Guthaben und Ausgabengrenzen | nächster Schlüssel |
| jeder andere Fehler, Zeitüberschreitung, Abbruch der Verbindung, unlesbare Antwort | technischer Fehler |

## Inhalte und Telemetrie

Eigener Code schreibt Eingaben und Ergebnisse der KI nie in Logs, Span-Attribute, Metrik-Tags oder Meldungen von Exceptions. Meldungen des Anbieters können die Eingabe wiederholen und zählen dazu. Nur mit `Telemetry:RecordSensitiveData` erscheinen Inhalte, in den Spans des SDK und in den EF-Core-Command-Logs ([telemetry.md](telemetry.md#ki)). Konto, Liste und Eintrag erfährt der Anbieter nicht, nur die Trace-ID des Aufrufs (Header `traceparent`).

## Tests

- `AiProviderHttpMessageHandler` ersetzt den Anbieter in `ApiHost` an der HTTP-Schnittstelle, SDK, Fehlerzuordnung und Reihenfolge der Schlüssel laufen echt. Ohne vorgegebene Antwort liefert er eine Störung, eine vergessene Antwort sieht so nie wie ein Erfolg aus.
- `ApiHost` schaltet den Hintergrunddienst ab, Tests starten das Bereinigen mit `ItemRefinementSteps.RunAsync`. Nur die Tests des Dienstes schalten ihn ein.
- In der Simulationsumgebung stellt `POST /ai-provider` der Steuer-App die Antwort des Anbieters ein, und `POST /item-refinement` startet das Bereinigen ([sync.md](sync.md#simulationsumgebung)).

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Eigene Bibliothek, die API startet nur den Dienst | Tests brauchen einen öffentlichen Runner, wie beim Aufräumen des Abgleichs. In der API wäre er nur für Tests öffentlich. |
| Suche alle 5 Sekunden statt eines Signals aus `/v1/sync` | Keine Anfrage kann warten, und kein Signal geht verloren. Neustart, Stillstand und abgeschaltetes Bereinigen sind dieselbe Abfrage, eigener Code zum Wiederanlauf fehlt. |
| Belegung mit Ablaufzeit in der Tabelle | Während des Aufrufs hält das Backend weder Transaktion noch Verbindung. Verworfen: Sperren über die Dauer des Aufrufs, Freigabe beim Herunterfahren (spart nur die Restzeit). |
| Suche und Bedingung des ersten Schreibens sind derselbe Ausdruck (`IsRefinable`) | Zwei Fassungen könnten auseinanderlaufen: gefunden, aufgerufen und jedes Mal verworfen. |
| Alle Artikel vor dem ersten Schreiben prüfen, auch den Platz auf der Liste | Sonst steht der erste Artikel auf der Liste, und der Rest der Eingabe ist verloren. |
| Weitere Artikel erst nach `applied` des ersten | Der Kern prüft beim Anlegen keine Bedingung, ein gelöschter Eintrag ließe sonst Artikel zurück. |
| Aufgeben speichert ein leeres Ergebnis | Unbrauchbar, aufgegeben und „Konto gelöscht“ nehmen so denselben Weg zum Zurücknehmen der Markierung. |
| Jeder unbekannte 400 ist ein technischer Fehler | Eine abgelehnte Eingabe kommt mit 200. Als unbrauchbar gewertet, gäbe das Backend bei einer geänderten Meldung zum Guthaben alle Einträge sofort und still auf. |
| Schlüssel nur 1 Minute überspringen | Ein Eintrag lebt mit seinen Wiederholungen rund dreieinhalb Minuten. Nach einer längeren Pause wären Einträge schon aufgegeben, obwohl der Schlüssel längst wieder geht. |
| Eigene Frist über den `TimeProvider` statt der Zeitgrenze des SDK | Die des SDK läuft in Echtzeit und beginnt mit jedem Schlüssel neu. |
| Keine eigene Metrik | Nichts liest sie. Verbrauch je Aufruf steht im Span des SDK. |
