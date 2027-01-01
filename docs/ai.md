# KI

Das Backend nutzt einen KI-Anbieter, bisher nur für das Bereinigen der Einkaufsliste ([#276](https://github.com/Murmli/MurmliV2/issues/276)). Welche Modelle es nutzt, Preise, Kosten, Limits und die Zugänge stehen nie in diesem Repo.

## Aufbau

`Murmli.Backend.Ai` ist die Bibliothek des Fachbereichs (ohne ASP.NET Core). `AddApi()` registriert sie mit `AddAi()` und gibt ihr den Katalog der Einkaufsliste mit (`RefinementCatalog`), sie nutzt `Murmli.Backend.Data` und `Murmli.Backend.Billing`, schreibt abgeglichene Daten nur über den Sync-Kern und bucht Credits nur über `CreditLedger` ([billing.md](billing.md#aufträge)).

- `ItemRefinements`: das [Bereinigen](#bereinigen). Öffentlich sind nur `ItemRefinementRunner` mit `RunAsync`, das alle fälligen Einträge bearbeitet und dann endet, und `RefinementCatalog`, den die API an `AddAi()` übergibt.
- `Providers`: die [Anbindung an den KI-Anbieter](#anbindung-an-den-ki-anbieter) hinter `IAiProvider`: ein Aufruf mit drei Ausgängen (beantwortet, unbrauchbar, technischer Fehler), der Test eines neuen Schlüssels und der eines Modells.
- `Settings`: das [Modell](#modell-wechseln) jeder Aktion, die [Schlüssel](#schlüssel) des Anbieters und die [Pause](#ki-pausieren) der KI. Öffentlich sind nur `AiModelEditor`, `AiKeyEditor` und `AiPauseEditor`, über die der Admin-Bereich sie liest und ändert, mit ihren Ergebnissen sowie `AiModelFormat` und `AiKeyFormat`.
- `ItemRefinementService` in der API ist der Hintergrunddienst, der den Runner startet ([Verarbeitung im Hintergrund](#verarbeitung-im-hintergrund)).

Die App spricht nie mit der KI. Einen Endpunkt, der das Bereinigen auslöst, gibt es nicht, und keine Anfrage des Abgleichs wartet auf die KI. Den Anbieter erreichen nur zwei Endpunkte des Admin-Bereichs: Ein neuer Schlüssel und ein neues Modell einer Aktion werden vor dem Speichern getestet ([Schlüssel ändern](#schlüssel-ändern), [Modell wechseln](#modell-wechseln)).

## Bereinigen

Aus einem rohen Eintrag der Einkaufsliste macht die KI einen oder mehrere Artikel, aus „Bananen, Brot und Tomaten“ etwa drei. Roh ist ein Eintrag, solange er `aiPending` trägt; woran der Server ihn erkennt und wann er die Markierung setzt und zurücknimmt, steht in [sync.md](sync.md#rohe-einträge).

- Bereinigt wird jeder rohe Eintrag, der nicht abgehakt ist, der älteste nach Ankunft am Server zuerst, ohne Höchstalter. Ein abgehakter bleibt roh und wird bereinigt, sobald jemand ihn zurückholt.
- Bereinigen kostet Credits. Jedes Bereinigen ist ein [Auftrag](#aufträge) der Aktionsart `refineShoppingListItem` (zugleich der Name des Spans), gleich wie viele Artikel daraus werden.
- Liegt die Zeit von Name, Menge und Einheit oder Kategorie nach der Uhr des Servers (die Uhr des Geräts geht vor), wartet der Eintrag, bis der Server sie erreicht: Das Ergebnis verlöre sonst gegen die eigenen Werte des Eintrags.
- Ist das Konto, das den Eintrag angelegt hat, gelöscht oder zum Löschen markiert, ruft das Backend die KI nicht auf: Der Text bleibt, die Markierung geht, und kein Auftrag startet. Einen offenen Auftrag gibt es bei seiner nächsten Runde auf: Es bucht ihn zurück, bei einem gelöschten Konto auch mit schon gespeichertem Ergebnis.
- Ist die KI dieses Kontos oder das Konto selbst [gesperrt](#ki-eines-kontos-sperren) oder kam der Eintrag vor dem Ende einer Sperre an, startet ebenfalls kein Auftrag, und die Markierung geht, auch bei einem abgehakten Eintrag. Ein offener Auftrag endet dagegen normal.
- Ist die KI für alle Konten [pausiert](#ki-pausieren), startet auch kein Auftrag, die Einträge behalten aber ihre Markierung und werden bereinigt, sobald die KI wieder läuft.

### Aufträge

Ein Auftrag ist das Bereinigen eines Eintrags. Ausgelöst hat ihn das Konto, das den Eintrag gemacht hat, auch in einer geteilten Liste. Es bezahlt ihn vorab selbst oder, als Mitglied einer [Abo-Teilung](billing.md#abo-teilung), deren Zahler; das entscheidet nur `CreditLedger.DebitAsync` ([billing.md](billing.md#aufträge)). Offene Aufträge sind die Zeilen in `ai.item_refinements`.

- Start: Ist der Kontostand des Zahlers gedeckt, bucht `CreditLedger.DebitAsync` den Preis ab (`RefineShoppingListItemPrice`, [billing.md](billing.md#einstellungen)) und legt in derselben Transaktion die Zeile an. Wurde der Eintrag seit der Suche geändert, abgehakt oder gelöscht, das Konto oder seine KI gesperrt, die KI für alle pausiert oder war eine andere Instanz schneller, startet nichts, und nichts wird abgebucht.
- Ein gestarteter Auftrag läuft zu Ende. Wiederholungen, ein Neustart und die Übernahme durch eine andere Instanz buchen nicht erneut ab und prüfen die Deckung nicht erneut, und ein geänderter Preis gilt erst für Aufträge, die danach starten.
- Ohne Deckung startet kein Auftrag. Der Eintrag bleibt roh und behält seine Markierung, eine Warteschlange dafür gibt es nicht.
- Nachholen: Die [Suche](#verarbeitung-im-hintergrund) findet rohe Einträge, deren Zahler gedeckt ist. Einen eigenen Auslöser braucht es deshalb nicht: Jede Buchung, die einen Kontostand über 0 hebt (Gutschrift, Rückbuchung, Verfall einer überzogenen Charge), wirkt mit der nächsten Suche, gleich auf welcher Instanz sie geschah und ob gerade eine lief. Ebenso ein Wechsel des Zahlers: Nach einer Freigabe findet die Suche die Einträge eines Mitglieds über den Kontostand des Zahlers, nach Austritt, Entfernen oder Auflösung wieder über den eigenen. Die ältesten Einträge kommen zuerst, über alle Konten, für die der Zahler bezahlt, und alle ihre Listen. Jeder Start prüft die Deckung neu, der Rest bleibt bis zur nächsten solchen Buchung liegen. Auch nach dem Ende einer [Pause](#ki-pausieren) findet die nächste Suche alles, was wartet.
- Nicht nachgeholt wird ein Eintrag, dessen Auftrag zurückgebucht ist, weil das Ergebnis unbrauchbar war oder alle Wiederholungen gescheitert sind: Er hat seine Markierung verloren. Ebenso wenig ein Eintrag, der vor dem Ende einer [Sperre der KI](#ki-eines-kontos-sperren) oder [des Kontos](authentication.md#konto-sperren) ankam.
- Rückbuchung: Gibt das Backend einen Auftrag auf, bucht es die Abbuchung genau einmal zurück (`CreditLedger.ReverseAsync`), als eigene Einheit und immer, bevor die Zeile verschwindet. Bricht es dazwischen ab, wiederholt die nächste Übernahme beides, und die schon gebuchte Rückbuchung ändert nichts mehr.
- Ein offener Auftrag überlebt das Konto, das ihn ausgelöst hat: Seine Zeile verliert nur das Konto. Bis zu etwa 2 Minuten später (dem Ende der Belegung oder der Wartezeit) gibt ihn die nächste Runde auf, denn es gibt niemanden mehr, in dessen Namen sie ein Ergebnis schreiben könnte, und bucht ihn dem Zahler zurück. Verschwindet mit dem Konto auch der Kontostand, der bezahlt hat, gibt es nichts zurückzubuchen. Hingenommen: Kommt das Ergebnis genau im Augenblick der Löschung, ist es verworfen und bleibt bezahlt.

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

| Ausgang | Wann | Folge | Credits |
| --- | --- | --- | --- |
| geschrieben | alle Artikel sind gültig und haben Platz auf der Liste | [Ergebnis schreiben](#ergebnis-schreiben) | Abbuchung bleibt |
| unbrauchbar | kein Artikel, ein Wert, den der Datentyp nicht annimmt, ein unlesbares oder abgeschnittenes Ergebnis, eine vom Anbieter abgelehnte Eingabe oder nicht genug Platz auf der Liste für alle Artikel | der Eintrag bleibt, wie er eingegeben wurde, die Markierung geht, kein neuer Versuch; das gilt auch für einen inzwischen abgehakten | Rückbuchung |
| verworfen | die KI hat geliefert, aber der Eintrag ist beim Schreiben abgehakt, gelöscht oder von Hand geändert oder seine Liste gelöscht | nichts wird geschrieben; ein abgehakter bleibt roh und wird mit einem neuen Auftrag bereinigt, sobald er zurückgeholt ist | Abbuchung bleibt |
| technischer Fehler | der Aufruf bringt keine Antwort auf die Eingabe: Anbieter oder Netz nicht erreichbar, Störung oder Überlastung, Zeitüberschreitung, Zugang abgelehnt, kein Schlüssel nutzbar, kein nutzbares [Modell](#modell-wechseln) eingetragen, unerwartete Exception; ebenso ein Schreiben, das der Kern mit `failed` beantwortet, und ein erstes Schreiben mit `rejected` (außer `noAccess`, dann ist die Liste gelöscht) | [Wiederholen](#wiederholen) | Abbuchung bleibt, erst das Aufgeben bucht zurück |

### Wiederholen

- Nach einem technischen Fehler bleibt der Eintrag roh. Das Backend wiederholt höchstens dreimal, 30, 60 und 120 Sekunden nach dem jeweils letzten Fehlversuch. Danach gibt es auf: Es bucht zurück, der Eintrag bleibt, wie er eingegeben wurde, die Markierung geht, und es ruft die KI für ihn nicht mehr auf.
- Fehlversuche und Zeitpunkt des nächsten stehen in der Datenbank. Ein Neustart setzt das Wiederholen fort, die Zahl beginnt dabei nicht neu.
- Wird der Eintrag abgehakt, gelöscht oder von Hand geändert, während sein Auftrag nach einem gescheiterten Aufruf auf die Wiederholung wartet, oder wird seine Liste gelöscht, ruft das Backend die KI nicht mehr auf und bucht zurück, sobald die Wiederholung fällig ist. Bis dahin bleibt der Auftrag offen, auch ohne seinen Eintrag. Das gilt auch für einen, der bis dahin abgehakt und wieder zurückgeholt wurde (`checked_changed_at` weicht ab).
- Holt jemand einen abgehakten Eintrag zurück, ist das ein neuer Auftrag, mit eigener Prüfung der Deckung, eigener Abbuchung und eigenen Fehlversuchen.
- Störungen der Datenbank, auch beim Lesen der [Schlüssel und Modelle](#schlüssel), und das Herunterfahren der Instanz zählen nicht als Fehlversuch.
- Ein gespeichertes Ergebnis, dessen Schreiben scheitert, wiederholt das Backend ohne neuen Aufruf. Ist der noch rohe Eintrag bis dahin abgehakt, gelöscht oder von Hand geändert oder seine Liste gelöscht, verwirft es das Ergebnis, und die Abbuchung bleibt; ein wieder zurückgeholter bekommt es noch. Gibt es nach dem letzten Fehlversuch auf, bleiben schon geschriebene Artikel stehen, zurückgebucht wird trotzdem der ganze Betrag.

### Ergebnis schreiben

- Der erste Artikel ersetzt den rohen Eintrag (`setFields` samt `aiPending: false`), mit der Bedingung, dass er noch bereinigt werden darf, geprüft unter der Sperre der Liste. Erst nach `applied` legt das Backend die weiteren Artikel an, mit der Sprache des Eintrags und ohne `freeText`, sie sind also nie roh.
- Geschrieben wird im Namen der Person, die den Eintrag gemacht hat ([Server als Schreiber](sync.md#server-als-schreiber)), auch wenn sie die Liste inzwischen verlassen hat. Nur das Zurücknehmen der Markierung allein läuft ohne Person, „zuletzt geändert von“ bleibt dabei stehen.
- Jeder Artikel ist ein eigenes Kommando in eigener Transaktion. Vor dem ersten speichert das Backend das Ergebnis samt den Kommando-IDs, ein unterbrochenes Schreiben läuft mit denselben IDs weiter, und kein Artikel entsteht doppelt.
- Einen weiteren Artikel, den der Kern ablehnt oder ignoriert (die Liste ist inzwischen voll, das Konto gelöscht), übergeht das Backend mit einer Warnung, die Abbuchung bleibt.
- Hingenommen: Löscht jemand den ersten Artikel oder sein Konto, während weitere noch zu schreiben sind, kommen diese nicht mehr.

### Verarbeitung im Hintergrund

- Jede Instanz der API bearbeitet bis zu 4 Einträge gleichzeitig und sucht alle 5 Sekunden nach fälligen. Zuerst übernimmt sie offene Aufträge, die fällig sind, dann startet sie neue: So bringt eine Rückbuchung ihre Deckung vor dem nächsten Start. Vor jedem Start sucht sie zuerst einen Eintrag, den eine [Sperre der KI](#ki-eines-kontos-sperren) oder [des Kontos](authentication.md#konto-sperren) ausschließt, und nimmt ihm nur die Markierung. Die Warteschlange ist die Tabelle der Artikel selbst: Beim Ankommen eines Eintrags entsteht nichts weiter, so geht auch nichts verloren, wenn die API stillsteht oder das Bereinigen abgeschaltet ist.
- `ai.item_refinements` hat eine Zeile je offenem Auftrag, mit dessen Id, dem Konto, das den Eintrag gemacht hat, dem Ende der Belegung bzw. dem Zeitpunkt des nächsten Versuchs, der Zahl der Fehlversuche und dem Ergebnis, bis es geschrieben ist. Danach verschwindet sie. Sie geht weder mit dem Eintrag noch mit dem Konto: Ohne sie wüsste niemand mehr, was zurückzubuchen ist ([database.md](database.md#ki)). Ihr Konto fehlt, wenn es seit dem Start gelöscht wurde. Es fehlt von Anfang an, wenn es da schon gelöscht oder zum Löschen markiert war oder eine Sperre den Eintrag ausschloss: Dann ist nichts abgebucht, und die Zeile dient nur dem Zurücknehmen der Markierung.
- Von mehreren Instanzen bekommt nur eine den Eintrag, sie belegt ihn für 2 Minuten. Endet sie mitten im Aufruf, bearbeitet ihn nach Ablauf der Belegung die nächste, dann mit einem zweiten Aufruf, nie mit einer zweiten Abbuchung oder einem zweiten Schreiben.
- Wer seine Belegung verloren hat, ändert an Auftrag und Eintrag nichts mehr und bucht nichts, nur den [Verbrauch](#verbrauch) seiner Antwort hält er noch fest: Jede Änderung der Zeile prüft das Ende der eigenen Belegung, ebenso das Lesen des Eintrags nach der Übernahme.
- Scheitert ein Start oder ein übernommener Auftrag an der Datenbank (etwa weil ein Kontostand gesperrt bleibt), lässt die Runde diesen Zahler mit allen Konten, für die er bezahlt, samt den übrigen fälligen Aufträgen aus, die er bezahlt hat, und bearbeitet die Einträge der anderen. Den ersten Fehler wirft sie am Ende.
- Scheitert der Dienst an der Datenbank, loggt er `ItemRefinementInterrupted`, und die betroffene Schleife pausiert 1 Minute.
- `ItemRefinement:Enabled=false` schaltet den Dienst ab (Standard `true`), `RunAsync` wirkt trotzdem. Rohe Einträge bleiben dann liegen und werden bereinigt, sobald er wieder läuft. Auch Einträge, die eine [Sperre der KI](#ki-eines-kontos-sperren) oder [des Kontos](authentication.md#konto-sperren) ausschließt, verlieren ihre Markierung erst dann. Der Schalter ist nicht die [Pause](#ki-pausieren): Er braucht einen Deploy und hält auch gestartete Aufträge an, samt Wiederholungen und Rückbuchungen. Um die KI im Betrieb anzuhalten, dient nur die Pause.
- Bei `aspire run` zeigt die Konsole von `api` die Suche alle 5 Sekunden als SQL-Logs, auch ohne Arbeit. Spans und exportierte Logs entstehen dabei nicht.

### Verbrauch

Je Antwort des Anbieters mit Verbrauch entsteht eine Zeile in `ai.usages`, bevor das Backend die Antwort prüft: auch für eine unbrauchbare, eine verworfene und eine, die nach dem Verlust der Belegung kommt. Ein zweiter Aufruf für denselben Auftrag ergibt eine zweite Zeile.

- Sie enthält die Id des Auftrags, die Aktionsart, das Modell, das geantwortet hat, Input- und Output-Tokens und den Zeitpunkt. Das Modell ist die Kennung aus der Antwort, sie kann vom eingetragenen [Modell](#modell-wechseln) abweichen. Kosten stehen nicht in der Tabelle, sie entstehen erst in der Auswertung ([Preise und Kosten](#preise-und-kosten)).
- `order_id` ist die Id der Abbuchung in `billing.bookings`. Dort stehen Zahler, auslösendes Konto, Credits und die Rückbuchung (Vorgang `reversal:<Id des Auftrags>`).
- Drei Arten von Aufrufen fehlen, auch wenn der Anbieter sie berechnet: solche ohne lesbare Antwort (etwa nach einer Zeitüberschreitung), solche, deren Zeile sich nicht speichern ließ, weil die Datenbank auch nach allen Retries gestört war oder der Prozess zwischen Antwort und Speichern endete, und jeder Test eines Modells im Admin-Bereich ([Modell wechseln](#modell-wechseln)).
- Gelesen wird die Tabelle nur für den Admin-Bereich: von der [Auswertung](#auswertung) und für die Vorschläge beim Anlegen eines [Preises](#preise-und-kosten). Ihre Zeilen bleiben ohne Frist. Nach einer Kontolöschung führen sie in der Datenbank nicht mehr zu diesem Konto: Die Abbuchung ist weg oder hat ihr auslösendes Konto verloren.

### Auswertung

Der Admin-Bereich summiert die Tabelle über einen wählbaren Zeitraum ([#326](https://github.com/Murmli/MurmliV2/issues/326)): Zahl der Antworten, Input- und Output-Tokens und [Kosten](#preise-und-kosten), je Tag, Modell und Aktionsart und insgesamt. Die Abfrage steht in `AiUsageReport` (`Murmli.Backend.Api/Admin`), den Endpunkt beschreibt [api.md](api.md#verbrauch-der-ki), die Seite [admin.md](admin.md#verbrauch-der-ki).

- Die Auswertung kennt nur Summen über alle Konten, ihre Antwort enthält weder Konten noch Aufträge. Für ein einzelnes Konto gibt es die [Nutzung je Konto](#nutzung-je-konto).
- Was in der Tabelle [fehlt](#verbrauch), fehlt auch in den Summen. Die Rechnung des Anbieters kann deshalb höher sein.
- Tage sind Kalendertage nach deutscher Zeit (`Europe/Berlin`), bei der Zeitumstellung also 23 oder 25 Stunden lang. Welcher Tag heute ist und wann ein Tag beginnt, rechnet nur `GermanCalendar` aus, „heute“ nach dem `TimeProvider`.
- Eine Aktionsart, die nur eine neuere Version kennt (etwa nach dem Zurückrollen eines Deploys), zählt mit ihrer Kennung mit.

### Preise und Kosten

Die Auswertung rechnet die Tokens mit den Preisen des Anbieters in US-Dollar um ([#327](https://github.com/Murmli/MurmliV2/issues/327)). Die Preise trägt ein Mensch im Admin-Bereich ein ([admin.md](admin.md#preise-der-ki), Endpunkte in [api.md](api.md#preise-der-ki)). Sie stehen nur in der Datenbank (`ai.model_prices`), echte nie in diesem Repo. Agents ändern Preise nur lokal und in Tests, dort sind alle erfunden.

- Ein Preis besteht aus dem Modell, dem ersten Tag, an dem er gilt, und je einem Betrag für eine Million Input- und Output-Tokens. Er gilt, bis ein neuerer desselben Modells beginnt. Je Modell und Tag gibt es höchstens einen, und 0 ist ein gültiger Betrag.
- Sein Modell muss Zeichen für Zeichen die Kennung sein, mit der der Anbieter antwortet (`model` in `ai.usages`). Bei aktuellen Modellen von Anthropic ist es dieselbe wie die für die Aktion eingetragene, bei älteren kann dort ein Alias ohne Datum stehen, während die Antwort die Kennung mit Datum nennt (Stand 2026-12-27). Schon eine andere Groß- und Kleinschreibung oder ein angehängtes Datum macht daraus ein anderes Modell.
- Jede Antwort zählt mit dem Preis, der an ihrem Tag nach deutscher Zeit galt, am ersten Tag eines Preises also schon mit ihm.
- Die Kosten je Tag, Modell und Aktionsart sind (Input-Tokens × Input-Betrag + Output-Tokens × Output-Betrag) ÷ 1.000.000, alle übrigen Summen addieren sie. Gerundet wird im Backend nie, erst in der Anzeige des Admin-Bereichs. Ein erfundenes Beispiel: 1.300 Input- und 70 Output-Tokens zu 123,45 $ und 678,90 $ je Million kosten 0,208008 $.
- Kosten sind nirgends gespeichert. Ein nachgetragener, korrigierter oder gelöschter Preis wirkt deshalb sofort auch auf vergangene Tage. Ein neuer Preis ab einem späteren Tag lässt die Tage davor, wie sie sind.
- Rabatte und besondere Tarife des Anbieters zählen nicht mit. Eine Umrechnung in Euro und einen Abgleich mit seiner Rechnung gibt es nicht.

Fehlt für ein Modell an einem Tag der Preis, auch weil sein erster erst später beginnt, rechnet die Auswertung weder mit 0 noch mit dem späteren. Für jede Summe, von einer Gruppe eines Tages bis zum ganzen Zeitraum, gilt dasselbe:

| Antworten in der Summe | Kosten | Vollständig |
| --- | --- | --- |
| keine | 0 | ja |
| alle haben einen Preis | Summe | ja |
| nur ein Teil hat einen Preis | Summe dieses Teils | nein |
| keine hat einen Preis | ohne Wert (`null`) | nein |

Jedes Anlegen, Korrigieren und Löschen eines Preises steht im Protokoll `ai.model_price_changes`, mit Modell, Konto, Zeitpunkt und dem Stand davor und danach (erster Tag und beide Beträge). Ohne alten Stand wurde der Preis angelegt, ohne neuen gelöscht.

- Preis und Protokoll schreibt nur `AiModelPriceEditor` (`Murmli.Backend.Api/Admin`), beides in einem `SaveChangesAsync`, also zusammen oder gar nicht ([database.md](database.md#ki)).
- Es gelten die Regeln des [Protokolls der Einstellungen](billing.md#protokoll): Kein Code ändert oder löscht eine Zeile, sie bleibt ohne Frist, und eine Kontolöschung leert nur `account_id`. Eine abgelehnte Änderung und eine Korrektur, die nichts ändert, bekommen keine Zeile.
- Eine Korrektur ändert den Tag und die Beträge, nie das Modell. Steht ein Preis beim falschen Modell, löscht man ihn und legt ihn neu an, so passt jede Zeile des Protokolls zu genau einem Modell.

### Nutzung je Konto

Vor einer [Sperre der KI](#ki-eines-kontos-sperren) lässt sich nachsehen, wie viel ein Konto sie nutzt ([#495](https://github.com/Murmli/MurmliV2/issues/495)): Die API nennt einem Menschen mit Zugang zum Admin-Bereich die Zahl der [Aufträge](#aufträge), die ein einzelnes Konto in einem Zeitraum ausgelöst hat, je Tag und insgesamt. Die Abfrage steht in `AdminAccountAiUsageReport` (`Murmli.Backend.Api/Admin`), den Endpunkt beschreibt [api.md](api.md#ki-nutzung-eines-kontos).

- Gezählt wird jeder gestartete Auftrag, gleich wem die Liste gehört, wer ihn bezahlt hat und wie er ausging. Er zählt einmal, auch wenn er wiederholt oder zurückgebucht wurde, und an dem Tag, an dem er gestartet ist. Wird ein Eintrag abgehakt und zurückgeholt, zählt er nur dann erneut, wenn er noch roh ist und für ihn ein neuer Auftrag startet ([Ausgänge](#ausgänge), [Wiederholen](#wiederholen)).
- Ein Eintrag, der auf Deckung wartet oder wegen einer Sperre oder der [Pause](#ki-pausieren) nicht starten darf, ist noch kein Auftrag und zählt nicht.
- Hat ein anderes Konto den Auftrag bezahlt und ist es inzwischen gelöscht, fehlt er: Die Abbuchung ist mit dem Zahler verschwunden.
- Gelesen werden die Abbuchungen in `billing.bookings`, denn `ai.usages` nennt kein Konto. Kostet einmal auch eine Aktion ohne KI Credits, muss die Abfrage sie ausschließen.
- Mit den Zahlen der [Auswertung](#auswertung) lassen sich diese nicht vergleichen: Dort zählen die Antworten des Anbieters, und ein Auftrag kann mehrere haben oder keine. Für Tage und Zeitraum gelten dieselben Regeln (`AiUsagePeriod`, `GermanCalendar`).
- Die Antwort nennt nie Einträge, Ergebnisse, Listen, Tokens oder Kosten. Mit dem Beginn seiner Löschung ist die Nutzung eines Kontos nicht mehr abrufbar.
- Einzeln, mit Menge und Zeitpunkt, aber ebenfalls ohne Inhalt, stehen die Aufträge eines Kontos in den [Buchungen](billing.md#lesen-für-den-admin-bereich) des Kontostands, der sie bezahlt hat.

## KI eines Kontos sperren

Ein Mensch mit Zugang zum Admin-Bereich kann die KI eines einzelnen anderen Kontos sperren und die Sperre wieder aufheben ([#489](https://github.com/Murmli/MurmliV2/issues/489)), auf der Seite [Sperren](admin.md#sperren) des Kontos oder über die Endpunkte in [api.md](api.md#sperre-der-ki), je mit einer Begründung. Agents tun das nur lokal und in Tests. Eine Frist hat die Sperre nicht.

- Mit der Sperre startet für das Konto kein neuer Auftrag, gleich für welche Funktion der KI, in welcher Liste und wer bezahlt. Es zählt nur das Konto, das den Auftrag auslöst: Einträge anderer Personen bereinigt das Backend weiter, auch in den Listen des gesperrten Kontos.
- Ein schon gestarteter Auftrag läuft zu Ende, samt seinen Wiederholungen. Als gestartet gilt auch einer, den ein anderes Konto bezahlt und dessen Abbuchung im Augenblick der Sperre gerade festgeschrieben wird.
- Die Einträge des Kontos bleiben, wie sie eingegeben wurden. Ihre Markierung geht mit der nächsten Suche, ohne Abbuchung, auch bei abgehakten, bei solchen ohne Deckung und bei solchen, deren Zeit noch nach der Uhr des Servers liegt (die Uhr des Geräts geht vor). Sonst sähen alle Mitglieder der Liste auf Dauer, dass die KI noch arbeitet. Ein neuer Eintrag trägt sie höchstens bis zur nächsten Suche.
- Nach dem Aufheben wird nur Neues bereinigt, nachgeholt nichts. Neu ist, was danach am Server ankommt: Ein Eintrag, den jemand während der Sperre ohne Netz gemacht hat, wird also bereinigt, wenn er erst nach ihr ankommt.
- Alles andere geht weiter: anmelden, Listen führen und teilen, Konto löschen.
- Die Geräte des Kontos erfahren mit dem nächsten Abgleich, dass seine KI gesperrt ist (`aiLocked`, [sync.md](sync.md#kontostatus)), nie warum oder von wem. Andere Personen erfahren nichts.
- Ist das ganze [Konto gesperrt](authentication.md#konto-sperren), gilt für die KI dasselbe, auch nach dem Aufheben. Beide Sperren sind unabhängig: Ein Auftrag startet erst wieder, wenn keine mehr gilt.
- Mit der [Sperre nach einer Erstattung](billing.md#auskunft) hat sie nichts zu tun, beide können zugleich gelten. Was sie für Abo, Credits und Abo-Teilung bedeutet, regelt [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23).

Im Code:

- `identity.users.is_ai_locked` sagt, ob die Sperre gilt, `identity.users.ai_excluded_until` hält den Zeitpunkt ihrer letzten Änderung, auch den des Aufhebens: Was bis dahin angekommen ist (`free_text_arrived_at`), geht nie mehr an die KI. Beide Spalten schreibt `AdminAiLockEditor` in der API, zusammen mit einer Zeile im Protokoll ([database.md](database.md#sperre-der-ki)), `ai_excluded_until` außerdem `AdminAccountLockEditor` bei jeder Änderung der [Sperre des Kontos](authentication.md#konto-sperren).
- `GetAccountsWithAi()` (`Murmli.Backend.Ai/Extensions`) liefert die Konten, für die ein Auftrag starten darf, während einer [Pause](#ki-pausieren) keines. Jede neue Funktion der KI fragt danach in der Transaktion ihrer Abbuchung.
- Das Protokoll (`identity.ai_lock_changes`) hält je Konto Sperren und Aufheben fest, mit Zeitpunkt, Begründung und dem Konto, das es getan hat. Es gelten die Regeln des [Protokolls der Rolle](authentication.md#zugang-zum-admin-bereich): Kein Code ändert einen Eintrag nachträglich, mit dem gelöschten betroffenen Konto verschwindet er, ohne das ändernde Konto bleibt er.

## KI pausieren

Ein Mensch mit Zugang zum Admin-Bereich kann die KI für alle Konten zugleich pausieren und wieder starten ([#493](https://github.com/Murmli/MurmliV2/issues/493)), ohne Deploy, auf der Seite [KI-Pause](admin.md#ki-pause) oder über die Endpunkte in [api.md](api.md#pause-der-ki), je mit einer Begründung. Agents tun das nur lokal und in Tests. Eine Frist hat die Pause nicht.

- Während der Pause startet für kein Konto ein neuer Auftrag, gleich für welche Funktion der KI, und nichts wird abgebucht.
- Ein schon gestarteter Auftrag läuft zu Ende, samt seinen Wiederholungen und der Rückbuchung. Als gestartet gilt auch einer, dessen Abbuchung im Augenblick der Pause gerade festgeschrieben wird.
- Rohe Einträge warten mit ihrer Markierung, auch solche, die erst während der Pause entstehen, gleich wie lange sie dauert. Danach findet sie die Suche, die ältesten zuerst, soweit der Kontostand ihres Zahlers reicht ([Nachholen](#aufträge)).
- Eine [Sperre der KI](#ki-eines-kontos-sperren) oder [des Kontos](authentication.md#konto-sperren) geht vor: Die Einträge eines gesperrten Kontos verlieren ihre Markierung auch während der Pause, und endet die Sperre vor der Pause, wird von ihnen nichts nachgeholt. Dasselbe gilt für Einträge gelöschter Konten.
- Alles andere geht weiter. Schlüssel und Modelle lassen sich auch während der Pause testen und ändern, denn ein Test ist kein Auftrag und bucht nichts.
- Eine Änderung gilt spätestens nach 5 Sekunden auf allen Instanzen: Eine Pause wirkt schon beim nächsten Start, nach dem Ende findet die nächste [Suche](#verarbeitung-im-hintergrund) die wartenden Einträge. Nur eine Instanz, deren Suche gerade an der Datenbank gescheitert ist, holt die Einträge erst nach ihrer Wartezeit von 1 Minute nach.
- Die Pause steht in der Datenbank und übersteht deshalb Neustart und Deploy. Eine ältere Version der API, die sie noch nicht kennt, startet nach einem Rollback trotzdem Aufträge.
- Die Geräte erfahren mit dem nächsten Abgleich, dass die KI pausiert ist (`aiPaused`, [sync.md](sync.md#kontostatus)), nie warum oder von wem.

Im Code:

- `ai.pause` hat genau eine Zeile und sagt, ob die Pause gilt. Sie und die Zeile im Protokoll (`ai.pause_changes`) schreibt nur `AiPauseEditor`, zusammen in einem `SaveChangesAsync` ([database.md](database.md#ki)). Eine gespeicherte Änderung loggt er als `AiPauseChanged`, ohne Begründung ([telemetry.md](telemetry.md#ki)).
- Ob die Pause einen Auftrag verhindert, fragt nur `GetAccountsWithAi()`: So gilt sie in der Suche und beim Start und für jede neue Funktion der KI von selbst. Keine Instanz merkt sie sich, anders als [Schlüssel](#schlüssel) und [Modelle](#modell-wechseln).
- Das Protokoll hält Pausieren und Starten fest, mit Zeitpunkt, Begründung und dem Konto, das es getan hat. Es gelten die Regeln des [Protokolls der Einstellungen](billing.md#protokoll): Kein Code ändert oder löscht einen Eintrag, ohne das ändernde Konto bleibt er, und eine abgelehnte Änderung bekommt keinen.

## Anbindung an den KI-Anbieter

`AnthropicProvider` nutzt das SDK `Anthropic` mit einem benannten `HttpClient`. Adresse, Schlüssel, Zeitgrenze, Wiederholungen des SDK (aus) und Aufzeichnung der Inhalte setzt der Code ausdrücklich, sonst entschieden Umgebungsvariablen darüber. `ANTHROPIC_CUSTOM_HEADERS` wirkt trotzdem: Das SDK liest die Variable selbst und schickt ihre Header mit jedem Aufruf mit, für die API darf sie nie gesetzt sein. Ein Versuch dauert höchstens 60 Sekunden, gleich wie viele Schlüssel er durchgeht.

### Einstellungen

`Anthropic:ApiKeys` und `Anthropic:Model` sind nur Startwerte, für die [Schlüssel](#schlüssel) und für das [Modell](#modell-wechseln) jeder Aktion. Beide dürfen fehlen. Den Start der API verhindert nur ein Wert, der kein Schlüssel bzw. keine Kennung sein kann (`ValidateOnStart`): bei den Schlüsseln ein leerer Eintrag, ein Anführungszeichen oder ein Zeichen, das kein sichtbares ASCII ist (auch ein Leerzeichen mitten im Schlüssel), beim Modell eine Kennung, die auch der Admin-Bereich ablehnt ([api.md](api.md#modelle-der-ki)). Die Meldung nennt nur den Namen der Einstellung. Startwerte testet die API nicht beim Anbieter, einen Tippfehler bemerkt also erst ein Aufruf.

| Einstellung | Inhalt | AppHost-Parameter (`secret: true`) |
| --- | --- | --- |
| `Anthropic:ApiKeys` | ein oder mehrere Schlüssel, durch Komma getrennt, in der Reihenfolge der Nutzung, etwa `key-1,key-2` (erfunden) | `anthropic-api-keys` |
| `Anthropic:Model` | Kennung eines Modells, etwa `example-model` (erfunden) | `anthropic-model` |

Kein Wert, ein leerer und `none` heißen: kein Startwert. Beide Parameter sind optional: Fehlt einer, reicht der AppHost `none` weiter (`AddOptionalSecretParameter`).

| Umgebung | Woher |
| --- | --- |
| Dev | GitHub-Secrets `ANTHROPIC_API_KEYS` und `ANTHROPIC_MODEL` im Environment `development`, weitergereicht über die AppHost-Parameter ([azure.md](azure.md#secret-parameter)); ein Mensch legt sie an, beide dürfen fehlen |
| lokal | wenn gewünscht, die User-Secrets `Parameters:anthropic-api-keys` und `Parameters:anthropic-model` des AppHost, je Entwickler gesetzt. Was jemand im Admin-Bereich ändert, ist mit dem nächsten Start des AppHost weg, seine Datenbank hat kein Volume. Ohne Schlüssel, ohne Modell und mit erfundenen ist jeder Aufruf ein technischer Fehler. |
| Tests über den AppHost | weder Schlüssel noch Modell, das Bereinigen ist abgeschaltet |
| Tests der API und Simulationsumgebung | erfundene Werte in `ApiHost`, `AiProviderHttpMessageHandler` ersetzt den Anbieter |
| Lasttests | dieselben erfundenen Werte, das Bereinigen ist abgeschaltet |

Einen Standard gibt es nirgends, auch nicht in `appsettings.Development.json`. Echte Schlüssel und Modelle stehen nie im Repo, auch nicht in Tests, Commits oder Pull Requests. Die Modelle sehen Konten mit Zugang im Admin-Bereich ([admin.md](admin.md#modelle-der-ki)), von einem Schlüssel nur Name und letzte vier Zeichen. `AnthropicOptions` bleibt `internal`.

### Modell wechseln

Jede Art einer Aktion der KI hat ihr eigenes Modell, eine Zeile mit Anbieter und Kennung in `ai.action_models` ([#384](https://github.com/Murmli/MurmliV2/issues/384)). Ein Mensch ändert es im Admin-Bereich ([admin.md](admin.md#modelle-der-ki)), über die Endpunkte in [api.md](api.md#modelle-der-ki), ohne Deploy und ohne Neustart. Danach:

1. Hat das neue Modell noch keinen [Preis](#preise-und-kosten), ihn eintragen. Sonst bleiben die Kosten unvollständig.
2. Das Secret `ANTHROPIC_MODEL` angleichen und deployen, bevor jemand die Datenbank löscht: Eine neue Datenbank bekommt den Startwert des letzten Deploys, und zwar für jede Aktion denselben.

Regeln:

- Startwert: Beim Start der API trägt `AiSettingsSeeder` das Modell aus `Anthropic:Model` bei jeder Aktion ein, die noch keins hat, mit dem Anbieter `anthropic` und ohne Eintrag im Protokoll. Ein eingetragenes überschreibt er nie.
- Lesen: `AiSettingsReader` liest die Modelle zusammen mit den Schlüsseln, eine Änderung gilt deshalb ebenso spätestens nach 120 Sekunden überall (`AiModelEditor.AppliesWithin`, [Schlüssel](#schlüssel)). Andere Aktionen behalten ihr Modell.
- Hat eine Aktion kein Modell oder eines von einem Anbieter, den diese Version nicht kennt, ist der Versuch ein technischer Fehler ohne Aufruf (`AiModelMissing`).
- Test: Bevor `AiModelEditor` ein Modell speichert, schickt `ItemRefiner.TestAsync` ihm die echte Anfrage der Aktion mit einem erfundenen Eintrag, höchstens 60 Sekunden lang und ohne Transaktion. Gespeichert wird es nur, wenn die Antwort vollständig ist und mindestens einen Artikel mit Namen enthält ([Antworten des Anbieters](#antworten-des-anbieters)). So zeigt sich vorher, ob es strukturierte Ausgaben nach dem JSON-Schema liefert (`output_config.format`), die Angabe `effort` annimmt und mit 4096 Tokens für die Ausgabe auskommt (denkt es vor der Antwort nach, zählt das mit). Wie gut es bereinigt, prüft der Test nicht.
- Die Schlüssel für den Test liest `IAiProvider.TestModelAsync` aus der Datenbank, nicht aus dem gemerkten Stand: Ein eben angelegter zählt schon. Ist einer abgelehnt oder erschöpft, nimmt der Test wie jeder Versuch den nächsten und überspringt ihn 1 Minute lang.
- Der Test kostet keine Credits, belegt keinen Eintrag, schreibt keine Zeile in `ai.usages` und zählt in keiner Metrik. Der Anbieter berechnet seine Tokens trotzdem.
- Wer ändert, nennt das Modell der Aktion, das er gesehen hat. Ist es ein anderes, auch erst seit dem Test, ändert sich nichts ([database.md](database.md#ki)).
- Protokoll: Jede Änderung schreibt im selben `SaveChangesAsync` eine Zeile in `ai.action_model_changes`: Aktion, Konto, Zeitpunkt, Anbieter und Kennung davor (leer, wenn die Aktion keins hatte) und danach. Es gelten die Regeln des [Protokolls der Einstellungen](billing.md#protokoll): Kein Code ändert oder löscht eine Zeile, sie bleibt ohne Frist, und eine Kontolöschung leert nur `account_id`. Eine abgelehnte Änderung und eine, die nichts ändert, bekommen keine Zeile.
- Eine neue Art einer Aktion kompiliert erst, wenn `AiModelEditor` auch ihren Test nennt (`Switch` ohne Standardfall).

### Schlüssel

Die Schlüssel stehen in `ai.provider_keys`, verschlüsselt mit dem [Schlüsselbund](database.md#schlüsselbund) ([#383](https://github.com/Murmli/MurmliV2/issues/383)). Ein Mensch verwaltet sie im Admin-Bereich ([Schlüssel ändern](#schlüssel-ändern)).

- Startwerte: Beim Start der API legt `AiSettingsSeeder` die Schlüssel aus `Anthropic:ApiKeys` an, mit den Namen „Startwert 1“, „Startwert 2“ und ohne Eintrag im Protokoll. Das geschieht nur, solange der Anbieter noch keine Zeile in `ai.provider_key_lists` hat. Danach gilt allein die Datenbank: Ein neuer Wert des Secrets wirkt nicht, und entfernte Schlüssel kommen nicht zurück, auch wenn keiner mehr übrig ist.
- Lesen: `AiSettingsReader` nutzt einen gelesenen Stand der Schlüssel und Modelle höchstens 1 Minute lang, gezählt ab dem Beginn der Abfrage. Ein Versuch, der kurz davor begonnen hat, läuft mit ihm noch bis zu 60 Sekunden. Eine Änderung gilt deshalb spätestens nach 120 Sekunden überall (`AiKeyEditor.AppliesWithin`). Einen abgelaufenen Stand nutzt er auch bei einer Störung der Datenbank nie, er könnte einen entfernten Schlüssel enthalten.
- Jeder Versuch beginnt mit dem Schlüssel an erster Stelle. Lehnt der Anbieter ihn ab (401) oder ist er erschöpft (Guthaben oder Ausgabengrenze), nimmt derselbe Versuch den nächsten und überspringt den abgelehnten 1 Minute lang, im Speicher je Instanz.
- Einen Schlüssel, den das jetzige Zertifikat nicht entschlüsselt, überspringt jeder Versuch (`AiKeyUnreadable`, bei jedem Lesen). Er bleibt stehen, bis ein Mensch ihn entfernt.
- Ist kein Schlüssel nutzbar, ist der Versuch ein technischer Fehler (`AiKeysUnavailable`).
- Ein Schlüssel muss zu genau einem Workspace des Anbieters gehören: Einer für die ganze Organisation verlangt in jedem Aufruf den Header `anthropic-workspace-id`, den das Backend nicht sendet. Hat er beim Anbieter ein Ablaufdatum, lehnt der ihn danach wie einen gesperrten ab (401). Stand der Doku des Anbieters vom 2026-12-27.
- Ein erschöpftes Guthaben meldet der Anbieter ohne eigenen Code, nur der Anfang der Meldung verrät es (`ExhaustedKeyMessageStarts`). Ändert er den Text, wird daraus ein gewöhnlicher technischer Fehler ohne Wechsel des Schlüssels.
- Logs nennen einen Schlüssel nur mit seiner Position.

### Schlüssel ändern

Im Admin-Bereich ([admin.md](admin.md#schlüssel-der-ki)) legt ein Mensch Schlüssel an, entfernt sie und ändert ihre Reihenfolge, über die Endpunkte in [api.md](api.md#schlüssel-der-ki). Einen gespeicherten Schlüssel zeigt keiner davon, nur Name und letzte vier Zeichen. Ein neuer steht an letzter Stelle.

Einen Schlüssel ersetzen:

1. Den neuen Schlüssel anlegen und an die gewünschte Stelle verschieben, dann den alten entfernen.
2. Den alten nach Ablauf der 120 Sekunden beim Anbieter sperren: Entfernen heißt nur, dass Murmli ihn nicht mehr nutzt.
3. Das Secret `ANTHROPIC_API_KEYS` angleichen und deployen, bevor jemand die Datenbank löscht: Eine neue Datenbank bekommt die Startwerte des letzten Deploys, sonst also wieder die alten Schlüssel.

Regeln:

- Test: Bevor `AiKeyEditor` einen neuen Schlüssel speichert, fragt `IAiProvider.TestKeyAsync` mit ihm die Liste der Modelle ab (`GET /v1/models`), höchstens 15 Sekunden lang, ohne Transaktion und ohne Kosten. Gespeichert wird nur einer, den der Anbieter annimmt. Ob er Guthaben hat, zeigt der Test nicht sicher: Das meldet der Anbieter womöglich erst bei einer Anfrage an ein Modell.
- Wer ändert, nennt alle Schlüssel des Anbieters in der Reihenfolge, die er gesehen hat. Ist der Stand ein anderer, auch erst seit dem Test, ändert sich nichts ([database.md](database.md#ki)).
- Protokoll: Jede Änderung schreibt im selben `SaveChangesAsync` eine Zeile in `ai.provider_key_changes`: Name, letzte vier Zeichen, Konto, Zeitpunkt, Position vorher (leer, wenn sie den Schlüssel angelegt hat) und nachher (leer, wenn sie ihn entfernt hat). Dass andere Schlüssel dadurch aufrücken, steht dort nicht. Es gelten die Regeln des [Protokolls der Einstellungen](billing.md#protokoll): Kein Code ändert oder löscht eine Zeile, sie bleibt ohne Frist, und eine Kontolöschung leert nur `account_id`. Eine abgelehnte Änderung bekommt keine Zeile.
- Im Klartext steht ein Schlüssel nur im Body der einen Anfrage, die ihn anlegt, und im Speicher. Seine Typen sind Klassen, keine Records (`ToString` gäbe ihn aus).

### Antworten des Anbieters

| Antwort | Ausgang |
| --- | --- |
| 200, vollständig, mit Text | beantwortet |
| 200 mit abgelehnter Eingabe, abgeschnitten, ohne Text oder außerhalb des Schemas; 413 | unbrauchbar |
| 401, 402, Ausgabengrenze (429 mit eigenem Code), 400 mit einer der bekannten Meldungen zu Guthaben und Ausgabengrenzen | nächster Schlüssel |
| jeder andere Fehler, Zeitüberschreitung, Abbruch der Verbindung, unlesbare Antwort | technischer Fehler |

Antworten auf den Test eines neuen Schlüssels ([Schlüssel ändern](#schlüssel-ändern)), die erste passende Zeile gilt:

| Antwort | Ausgang |
| --- | --- |
| 200, lesbar | angenommen |
| 401 | abgelehnt, `invalid` |
| 402, Ausgabengrenze, 400 mit einer der bekannten Meldungen (wie oben) | abgelehnt, `exhausted` |
| 403 | abgelehnt, `forbidden` |
| jede andere 4xx außer 408 und 429 | abgelehnt, `other` |
| alles andere | kein Ergebnis, der Schlüssel wird nicht gespeichert |

Antworten auf den Test eines Modells ([Modell wechseln](#modell-wechseln)), auch hier gilt die erste passende Zeile:

| Antwort | Ausgang |
| --- | --- |
| 401, 402, Ausgabengrenze, 400 mit einer der bekannten Meldungen (wie oben) | nächster Schlüssel; gibt es keinen nutzbaren mehr, abgelehnt, `noUsableKey` |
| 200, vollständig, mit mindestens einem Artikel samt Namen | angenommen |
| 200, abgeschnitten (`max_tokens`) | abgelehnt, `outputTruncated` |
| 200, jede andere lesbare | abgelehnt, `answerUnusable` |
| 404 | abgelehnt, `unknownModel` |
| 403 | abgelehnt, `forbidden` |
| jede andere 4xx außer 408 und 429 | abgelehnt, `requestRejected` |
| alles andere | kein Ergebnis, das Modell wird nicht gespeichert |

## Inhalte und Telemetrie

Eigener Code schreibt Eingaben und Ergebnisse der KI nie in Logs, Span-Attribute, Metrik-Tags oder Meldungen von Exceptions. Meldungen des Anbieters können die Eingabe wiederholen und zählen dazu. Nur mit `Telemetry:RecordSensitiveData` erscheinen Inhalte, in den Spans des SDK und in den EF-Core-Command-Logs ([telemetry.md](telemetry.md#ki)). Konto, Liste und Eintrag erfährt der Anbieter nicht, nur die Trace-ID des Aufrufs (Header `traceparent`).

## Tests

- `AiProviderHttpMessageHandler` ersetzt den Anbieter in `ApiHost` an der HTTP-Schnittstelle, SDK, Fehlerzuordnung und Reihenfolge der Schlüssel laufen echt. Ohne vorgegebene Antwort liefert er eine Störung, eine vergessene Antwort sieht so nie wie ein Erfolg aus. Die Antwort auf den Test eines neuen Schlüssels stellt ein Test eigens ein (`KeyTestAnswer`), der Test eines Modells bekommt dieselbe wie ein Bereinigen.
- `ApiHost` schaltet den Hintergrunddienst ab, Tests starten das Bereinigen mit `ItemRefinementSteps.RunAsync`. Nur die Tests des Dienstes schalten ihn ein.
- In der Simulationsumgebung stellt `POST /ai-provider` der Steuer-App die Antwort des Anbieters ein, `POST /item-refinement` startet das Bereinigen, und `POST /credits` schreibt Credits gut ([sync.md](sync.md#simulationsumgebung)).

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Eigene Bibliothek, die API startet nur den Dienst | Tests brauchen einen öffentlichen Runner, wie beim Aufräumen des Abgleichs. In der API wäre er nur für Tests öffentlich. |
| Suche alle 5 Sekunden statt eines Signals aus `/v1/sync` | Keine Anfrage kann warten, und kein Signal geht verloren. Nach einem Stillstand oder bei wieder eingeschaltetem Bereinigen findet dieselbe Suche die rohen Einträge, unterbrochene Aufträge findet die Übernahme über ihre abgelaufene Belegung. |
| Belegung mit Ablaufzeit in der Tabelle | Während des Aufrufs hält das Backend weder Transaktion noch Verbindung. Verworfen: Sperren über die Dauer des Aufrufs, Freigabe beim Herunterfahren (spart nur die Restzeit). |
| Suche und Bedingung des ersten Schreibens sind derselbe Ausdruck (`IsRefinable`) | Zwei Fassungen könnten auseinanderlaufen: gefunden, aufgerufen und jedes Mal verworfen. |
| `IsRefinable` kennt weder die [Sperre der KI](#ki-eines-kontos-sperren) noch die [des Kontos](authentication.md#konto-sperren) noch die [Pause](#ki-pausieren) | Der Ausdruck ist auch die Bedingung des ersten Schreibens: Mit einer Sperre oder der Pause darin verlöre ein laufender Auftrag sein bezahltes Ergebnis. Wer einen Auftrag starten darf, sagt deshalb ein zweiter Ausdruck (`GetOrderableItems`), den Suche und Start gemeinsam nutzen. Zwei Fassungen fänden einen Eintrag immer wieder, ohne ihn je zu starten. |
| Zeitpunkt der letzten Änderung neben dem Schalter der Sperre | Nur mit dem Schalter würde nach dem Aufheben alles nachgeholt, dem die Suche die Markierung noch nicht genommen hat, etwa nach einer kurzen Sperre, bei einer gesperrten Liste oder abgeschaltetem Bereinigen. Verworfen: alle Markierungen in der Transaktion der Sperre zurücknehmen (hielte Konto, Kontostand und viele Bereiche zugleich und verfehlte jeden Eintrag, der danach ankommt). |
| Sperre und Pause prüft der Start in der Transaktion der Abbuchung, ohne eine Zeile zu sperren | Was zwischen Suche und Start gesperrt oder pausiert wird, gilt so noch. Verworfen: `FOR SHARE` auf das auslösende Konto (die Abbuchung hält da schon den Kontostand, eine Kontolöschung das Konto: Deadlock). |
| Die [Pause](#ki-pausieren) liest jede Suche und jeder Start aus der Datenbank | Verworfen: sie 1 Minute zu merken wie Schlüssel und Modell. So lange starteten auf anderen Instanzen noch Aufträge und buchten ab. |
| Die [Pause](#ki-pausieren) als eigener Zustand | Verworfen: alle Schlüssel entfernen (Aufträge starteten weiter, buchten ab und gäben ihre Einträge nach den Wiederholungen auf), `ItemRefinement:Enabled=false` (braucht einen Deploy und hält auch gestartete Aufträge an). |
| Ein neuer Eintrag eines gesperrten Kontos wird erst markiert und dann von der Suche zurückgenommen | Verworfen: ihn beim Anlegen nicht zu markieren. Dafür bräuchte der Sync-Kern Wissen über die KI, und die Suche bliebe für schon wartende Einträge trotzdem nötig. |
| Alle Artikel vor dem ersten Schreiben prüfen, auch den Platz auf der Liste | Sonst steht der erste Artikel auf der Liste, und der Rest der Eingabe ist verloren. |
| Weitere Artikel erst nach `applied` des ersten | Der Kern prüft beim Anlegen keine Bedingung, ein gelöschter Eintrag ließe sonst Artikel zurück. |
| Ein unbrauchbares Ergebnis wird als leeres gespeichert, bevor zurückgebucht wird | Nach einem Absturz dazwischen entscheidet so nicht ein zweiter Aufruf neu. Es nimmt denselben Weg wie der Auftrag, dessen letzte Wiederholung gescheitert ist: zurückbuchen, Markierung zurücknehmen, Zeile löschen. |
| Die Zeile in `ai.item_refinements` ist der offene Auftrag | Belegung, Fehlversuche und Auftrag haben dieselbe Lebensdauer. Verworfen: eine eigene Tabelle für Aufträge und eine Spalte für den Zahler (ihn kennt schon die Abbuchung). |
| Der Auftrag überlebt das Konto, das ihn ausgelöst hat | Bezahlt haben kann ihn ein anderes Konto, und nur die Zeile weiß, was zurückzubuchen ist. Verworfen: die Zeile mit dem Konto löschen. |
| Nachholen ist die Suche selbst | Kein Aufruf aus Gutschrift oder Rückbuchung, kein Ereignis, das verloren gehen kann. Verworfen: ein Anstoß nach jeder Buchung. |
| Nach der Übernahme liest eine Anweisung Zeile, Eintrag und Konto zusammen | Getrennt gelesen, könnte eine angehaltene Instanz ihre Belegung verlieren, bevor sie den Eintrag liest. Sie sähe das schon geschriebene Ergebnis der nächsten, hielte es für eine Änderung von Hand und buchte einen gelieferten Auftrag zurück. |
| Ein Zahler, dessen Start oder übernommener Auftrag scheitert, fällt für den Rest der Runde weg | Ein gescheiterter Start hinterlässt nichts, sein Eintrag bliebe der älteste, und jede Runde bräche an ihm ab. Mehrere fällige Aufträge eines Zahlers beendeten ebenso jede Runde vor dem nächsten Start: Ein einziger gesperrter Kontostand hielte das Bereinigen aller Konten auf. Verworfen: nur den gescheiterten Auftrag übergehen, bei vielen wären die ersten wieder fällig, bevor die Runde zu neuen Einträgen kommt. |
| Jeder unbekannte 400 ist ein technischer Fehler | Eine abgelehnte Eingabe kommt mit 200. Als unbrauchbar gewertet, gäbe das Backend bei einer geänderten Meldung zum Guthaben alle Einträge sofort und still auf. |
| Schlüssel in der Datenbank, im Secret nur der Startwert ([#383](https://github.com/Murmli/MurmliV2/issues/383)) | Ein Schlüssel lässt sich so ohne Deploy wechseln, etwa wenn er gesperrt ist. Verworfen: fehlende Schlüssel bei jedem Start aus dem Secret nachtragen (ein entfernter käme zurück). |
| Modell je Aktion in der Datenbank, im Secret nur der Startwert ([#384](https://github.com/Murmli/MurmliV2/issues/384)) | Ein Wechsel braucht so keinen Deploy, und jede Aktion kann ein anderes Modell haben. Verworfen: den Wert des Secrets bei jedem Start übernehmen (überschriebe die Änderung aus dem Admin-Bereich). |
| Test eines Modells mit der echten Anfrage der Aktion | Ein Modell, das der Anbieter kennt, kann trotzdem das Schema oder `effort` ablehnen oder zu lange Antworten geben. Dann scheiterte jeder Aufruf, und das Backend gäbe jeden neuen Eintrag nach den Wiederholungen auf. Verworfen: das Modell beim Anbieter nur nachschlagen (kostete nichts, zeigte aber nur, dass es die Kennung gibt). |
| Test eines Modells ohne Zeile in `ai.usages` und ohne Metrik | Er gehört zu keinem Auftrag, und Kosten je Aktion sollen nur Aufrufe für Einträge zeigen. Hingenommen: Die Rechnung des Anbieters ist um die Tests höher. |
| Test eines neuen Schlüssels über die Liste der Modelle | Sie braucht kein Modell und kostet nichts. Verworfen: eine kleine Anfrage an das Modell (zeigte auch ein leeres Guthaben, kostete aber jedes Mal und scheiterte auch an einem falschen Modell), ohne Test speichern (ein Tippfehler fiele erst beim nächsten Bereinigen auf). |
| Schlüssel nur 1 Minute überspringen | Ein Eintrag lebt mit seinen Wiederholungen rund dreieinhalb Minuten. Nach einer längeren Pause wären Einträge schon aufgegeben, obwohl der Schlüssel längst wieder geht. |
| Eigene Frist über den `TimeProvider` statt der Zeitgrenze des SDK | Die des SDK läuft in Echtzeit und beginnt mit jedem Schlüssel neu. |
| Eine Metrik für den Verbrauch, aufgezeichnet in `AnthropicProvider` ([telemetry.md](telemetry.md#ki)) | Die Kosten je Art der Aktion samt der Aufrufe, deren Antwort nichts taugt, ergeben sich so ohne Auswertung einzelner Spans. |
| Der Verbrauch jeder Antwort außerdem in der Datenbank ([Verbrauch](#verbrauch)) | Die Metrik kennt weder Auftrag noch Konto und läuft mit ihrer Aufbewahrung aus. Verworfen: Spalten in `ai.item_refinements` (die Zeile verschwindet mit dem Auftrag, und ein Auftrag kann mehrere Antworten haben), eine Konto-Spalte (die Abbuchung kennt das Konto schon), ein Fremdschlüssel auf die Abbuchung (die Zeile überlebt sie), gespeicherte Kosten (die Tokens bleiben richtig, wenn jemand einen Preis nachträgt oder korrigiert). Tokens aus dem Cache des Anbieters fehlen, weil das Backend ihn nicht nutzt: Wer ihn einschaltet, muss sie ergänzen, denn `input_tokens` enthält sie nicht. |
| Tage der [Auswertung](#auswertung) nach deutscher Zeit, gruppiert in SQL | Die Datenbank liest leicht Hunderttausende Zeilen, die API bekommt nur eine je Tag, Modell und Aktionsart und ergänzt die Tage ohne Verbrauch. Verworfen: Tage nach UTC, eine Antwort kurz nach Mitternacht zählte dann zum Vortag. |
| Die [Nutzung je Konto](#nutzung-je-konto) nur für ein einzelnes, gezielt genanntes Konto | Entscheidung von Manu (2026-12-31): Wer über eine Sperre der KI entscheidet, muss sehen, wie viel das Konto sie nutzt. Nur dafür ist die Entscheidung aus [#326](https://github.com/Murmli/MurmliV2/issues/326) aufgehoben, Verbrauch nie je Konto auszuwerten. Eine Rangliste und einen Vergleich über mehrere Konten gibt es bewusst nicht. Seit 2027-01-01 nennt die API für ein solches Konto auch die [Buchungen](billing.md#entscheidungen) einzeln. |
| Die [Nutzung je Konto](#nutzung-je-konto) zählt Abbuchungen | Eine Abbuchung entsteht genau einmal je Auftrag, beim Start, und nennt das auslösende Konto. Verworfen: `ai.usages` (kein Konto, und je Antwort eine Zeile), ein eigener Zähler je Konto und Tag (ein zweiter Stand, der abweichen kann und ältere Aufträge nicht kennt). |
| Einfacher Index auf `answered_at` | Er reicht. Gemessen am 2026-12-25 in `postgres:18` mit 1 CPU und 2 GiB und 2 Millionen erfundenen Zeilen über drei Jahre: ein Jahr (rund 665.000 Zeilen) in 315 ms, 30 Tage (rund 55.000) in 34 ms, beides über den Index. Verworfen: ein Index, der auch die übrigen Spalten enthält. |
| Ein [Preis](#preise-und-kosten) gilt nur für genau die Kennung, mit der der Anbieter antwortet | Sie nennt das Modell, das wirklich gearbeitet hat, und ein Preis unter einer anderen Kennung fällt als fehlend auf. Verworfen: das für die Aktion eingetragene Modell (steht nicht am Verbrauch und kann von der Antwort abweichen), ein Vergleich nur nach dem Anfang oder ohne Groß- und Kleinschreibung (träfe auch ein anderes Modell, und die falschen Kosten sähen vollständig aus). |
| Ein fehlender Preis macht die Summe unvollständig | Zu niedrige Kosten sähen sonst aus wie richtige. Verworfen: mit 0 oder mit dem ersten späteren Preis rechnen. |
| Kosten in C# nach dem Summieren in SQL, mit `decimal` und ohne zu runden | Ein Preis gilt für ganze Tage, die Tokens eines Tages kosten zusammen also genau so viel wie ihre Antworten einzeln. Verworfen: in SQL rechnen (der Preis des Tages wäre dort eine Unterabfrage je Gruppe), im Backend runden (die Kosten weniger Antworten verschwänden, und ihre Summe wäre falsch). |
| US-Dollar fest, ohne Spalte für die Währung | Nur so lassen sich alle Kosten addieren. Verworfen: eine Währung je Preis (Summen bräuchten Wechselkurse je Tag). |
| Eigene Tabelle für das Protokoll der Preise | Wie bei den Einstellungen ([billing.md](billing.md#entscheidungen)) bleibt es im eigenen Schema, und Tag und Beträge behalten ihre Typen. Verworfen: `billing.setting_changes` mitnutzen (kennt nur einen Namen und einen Text als Wert). |
