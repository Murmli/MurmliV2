# Admin-Bereich

Eigene Web-App für die Verwaltung von Murmli, in Dev die Container App `admin`. Freigeschaltete Konten sehen und ändern hier die [Einstellungen](#einstellungen) zu Abo und Credits, sehen den [Verbrauch der KI](#verbrauch-der-ki) samt Kosten, pflegen die [Preise](#preise-der-ki) dafür, legen für jede Aktion der KI das [Modell](#modelle-der-ki) fest, verwalten die [Schlüssel](#schlüssel-der-ki) des KI-Anbieters, suchen einzelne [Konten](#user), [korrigieren deren Credits](#credits-korrigieren) und vergeben und entziehen ihnen den Zugang, also die [Rolle `admin`](#rolle). Ohne [Zugang](#zugang) gibt es nur die [Anmeldung mit Apple oder Google](#anmeldung-und-session), die eigene Konto-ID und das Abmelden. Anmelden kann sich jedes Konto, eine erste Anmeldung legt wie in der App eines an. Freischalten kann es nur ein Mensch, für gewöhnlich auf der Seite [Rolle](#rolle) des Kontos ([authentication.md](authentication.md#zugang-zum-admin-bereich)).

## Aufbau

- Angular 22 mit Tailwind 4 in `src/admin`, statisch gebaut und ausgeliefert von nginx aus `src/admin/Dockerfile`. `nginx.conf` ersetzt dort `conf.d/default.conf`, die `nginx.conf` des Images bleibt. Alles Dynamische läuft im Browser.
- Unter `src/app` hat jedes Feature seinen Ordner und darin jede Komponente einen eigenen, nur `start/`, `not-found/` und `no-access/` bestehen allein aus ihrer Komponente. Daneben enthält `session/` den Zustand von [Anmeldung](#anmeldung-und-session) und [Zugang](#zugang), `shared/` Bausteine, die kein Feature kennen, und `layout/` den Rahmen um jede Seite. Die Routen stehen in `src/app/app.routes.ts`: die Startseite ([Übersicht](#übersicht), `start/`), `/einstellungen` ([Einstellungen](#einstellungen), `settings/`), `/ki-verbrauch` ([Verbrauch der KI](#verbrauch-der-ki), `ai-usage/`), `/ki-preise` ([Preise der KI](#preise-der-ki), `ai-model-prices/`), `/ki-modelle` ([Modelle der KI](#modelle-der-ki), `ai-models/`), `/ki-schluessel` ([Schlüssel der KI](#schlüssel-der-ki), `ai-keys/`), `/user` mit der Suche nach einem Konto, darunter `/user/<Konto-ID>` mit dem Konto, `/user/<Konto-ID>/credits` mit seinen Credits und `/user/<Konto-ID>/rolle` mit seiner Rolle ([User](#user), `users/`), und für jeden unbekannten Pfad „Seite nicht gefunden“ (`not-found/`). Alle erscheinen erst nach der Anmeldung und nur mit [Zugang](#zugang).
- Den Rahmen setzt `App` (`app.html`) aus `layout/` zusammen: links die Seitenleiste mit allen Seiten (`navigation/`), in der Kopfzeile der Button, der sie auf- und zuklappt, der Pfad aus Bereich und Seite (`breadcrumbs/`) und das Menü des Kontos mit Konto-ID und Abmelden (`account-menu/`). Auf dem Telefon öffnet der Button die Seitenleiste über der Seite, eine gewählte Seite schließt sie wieder. Welche Seiten Seitenleiste und Pfad kennen, steht nur in `areas.ts`: Bereich, Reihenfolge, Bezeichnung, Adresse (dieselbe wie in der Route) und Symbol. Unterhalb einer Seite geht der Pfad mit den Titeln der geschachtelten Routen weiter, bei einem Konto also „User“, „Konto“, „Credits“, nie mit der ID. Eine Adresse ohne Eintrag zeigt den Titel ihrer Route. Zugeklappt bleibt die Seitenleiste nur bis zum Neuladen: Das Cookie, das der Baustein dafür schreibt, verfällt durch `sidebarCookieMaxAge: 0` in `app.config.ts` sofort.
- `shared/` enthält, was jede Seite nutzt, die etwas ändert: `ConfirmDialog` lässt eine Änderung in einem Dialog aus `@angular/cdk` bestätigen ([Entscheidungen](#entscheidungen)), seinen Inhalt gibt die Seite vor. Escape und „Abbrechen“ brechen ab, ein Klick neben den Dialog bewirkt nichts. Verschwindet die Seite dahinter, etwa mit dem Ende der Session, schließt er sich, und nichts wird gesendet. Es ist nie mehr als eine Bestätigung offen, ein Menü oder die Seitenleiste des Telefons hindert sie aber nicht. Wo ein Schritt Daten löscht, ist der bestätigende Button rot (`isDestructive`). `ChangeHistory` zeigt die bisherigen Änderungen, sobald es im Template erscheint: Überschrift und Button zum Auf- und Zuklappen gehören der Seite. Es braucht dafür die Änderungen selbst oder die Adresse eines Endpunkts, der wie [`GET /v1/admin/settings/{name}/changes`](api.md#einstellungen) antwortet, und eine Funktion, die einen Wert in Worte fasst. Ohne die Funktion zeigt es weder alten noch neuen Wert. Eine Änderung kann außerdem selbst nennen, was geschehen ist (`action`) und warum (`reason`), beides steht dann über den Werten. Verlangt eine Änderung eine Begründung, ist deren Feld immer `ReasonField` samt den Meldungen dazu, geprüft mit `validateReason` aus `reason.ts`. Eine Meldung, dass gerade etwas läuft, ist immer ein `ProgressMessage`, ein Ring und daneben oder darunter der Text, den die Seite vorgibt. Der Ring dreht sich, bei reduzierter Bewegung im System pulsiert er stattdessen. Wie etwas ausging, zeigt `Message` (`appMessage`) mit Symbol und Text, Erfolg (`success`) oder Fehler (`error`), ebenso eine Warnung (`warning`). Die Rolle, `status` oder `alert`, setzt die Seite. `withRefreshableList` ist der gemeinsame Teil der Stores für [Preise](#preise-der-ki), [Modelle](#modelle-der-ki) und [Schlüssel](#schlüssel-der-ki): Sie laden ihre Liste nach einer Änderung neu, und scheitert das, bleibt die alte stehen und gilt als veraltet (`isOutdated`). Wie eine Änderung ausging, findet `storeChange` heraus, für Modelle und Schlüssel über `changeAiSettings`, das auch den Test beim Anbieter auswertet. Außerdem liegen dort `DayChart`, das [Diagramm](#verbrauch-der-ki) mit einem Wert je Tag, `CopyText` für einen Text samt Button, der ihn kopiert, und Meldung dazu, `ScrollRegion` für Tabellen, die breiter als ein Telefon sind (sie scrollen in sich und sind mit der Tastatur erreichbar), `NumberField` für jedes Zahlenfeld (getippt nimmt es nur Ziffern an, wo Nachkommastellen erlaubt sind, auch Komma und Punkt, [Entscheidungen](#entscheidungen)) und `DateField` für jedes Datumsfeld: Die eigene Bindung von Signal Forms behielte bei einem halb gelöschten Datum den alten Tag, derselbe Tag gälte danach nicht als Änderung. Die Schnellauswahl füllte das Feld dann nicht wieder, und die Meldung zu einem abgelehnten Zeitraum bliebe stehen, obwohl das Datum wieder vollständig ist.
- Eine neue Seite beginnt oben. Zurück führt von einem Konto an dieselbe Stelle der Treffer ([User](#user)), eine Seite, die ihre Daten erst laden muss, beginnt auch dann oben. Ein neuer Zeitraum beim [Verbrauch der KI](#verbrauch-der-ki) scrollt nicht nach oben. Solange er lädt, fehlt aber der bisherige Verbrauch: Passt die Seite ohne ihn ganz ins Fenster, steht sie danach trotzdem oben. Verschwindet beim Wechsel das Element mit dem Fokus, setzt `App` ihn auf `main`, ohne zu scrollen. Vorrang hat die neue Seite, wenn sie ihn mit `replaceLostFocus` selbst setzt, etwa auf „Gewähltes Konto“.
- Ein anderer Parameter im Pfad, etwa ein anderes Konto, ist eine andere Seite (`PageReuse` in `shared/`). Angular behielte sonst die Komponente samt Store, und Eingabe, Meldungen und späte Antworten des einen Kontos erschienen beim nächsten.
- Die Oberfläche gibt es nur auf Deutsch, die Texte stehen direkt in den Templates. Ausgenommen sind die Titel der Routen (`app.routes.ts`), in `layout/` die Bezeichnungen der Bereiche und Seiten (`areas.ts`), in `settings/` die Überschriften, Bezeichnungen und Erklärungen der Einstellungen (`setting-text.ts`) und die Wörter, die zur Darstellung eines Werts gehören (`setting-value.ts`, „kein Eintrag“ in `setting-item/setting-item.ts`), in `ai-usage/` die Wörter zur Darstellung der Kosten (`ai-cost.ts`), in `ai-model-prices/` die zur Darstellung eines Preises und seiner Änderungen (`ai-model-price-value.ts`), in `ai-models/` die zur Darstellung eines Modells (`ai-model-value.ts`), in `ai-keys/` die zur Darstellung eines Schlüssels und seiner Änderungen (`ai-key-value.ts`), in `users/` die zur Darstellung einer Änderung der Rolle (`account-role-value.ts`) und in `shared/` die Namen der KI-Anbieter (`ai-provider-text.ts`) und der Aktionen der KI (`ai-action-text.ts`).
- Buttons, Menü, Seitenleiste und die anderen Bausteine der Oberfläche kommen aus Spartan ([Entscheidungen](#entscheidungen)). Ihr Verhalten liefert `@spartan-ng/brain`, ihr Aussehen steht in Kopien unter `src/helm`, die der Code als `@spartan-ng/helm/<name>` importiert. Die Kopien erzeugt nur der Generator, angepasst werden sie mit Klassen im Template oder in `src/styles.css`.
- Das Theme steht in `src/styles.css` und ist immer hell, auch wenn das System dunkel eingestellt ist: Weiß, Grau und schwarze Schrift aus dem Theme `neutral` von Spartan, dazu das Orange von Murmli. Seine Namen haben feste Aufgaben:

  | Name | Aufgabe |
  | --- | --- |
  | `primary` | nur Fläche, etwa der bestätigende Button, immer mit schwarzer Schrift: Weiß und dunkles Orange sind darauf zu schwach |
  | `primary-text` | Links |
  | `primary-strong` | Umriss des Fokus, Symbol der aktuellen Seite, gewählter Radiobutton, Ring von `ProgressMessage`, gewählter Tag und Regler in `DayChart` |
  | `primary-soft` | Hintergrund der aktuellen Seite in der Seitenleiste |
  | `destructive` | Fehler und der Button, der Daten löscht (weiße Schrift) |
  | `success` | Symbol einer Erfolgsmeldung |
  | `warning`, `warning-fill` | dunkle Linie und gelbe Fläche im Dreieck einer Warnung, nur über die Klasse `warning-icon`, der Text daneben ist schwarz |
  | `warning-soft` | Hintergrund des Kastens um eine Warnung, die niemand übersehen darf, etwa vor dem Löschen von Daten, nur über die Klasse `warning-box`, sein Rand ist `warning-fill` |
  | `chart-bar` | Balken in `DayChart` |

### Anmeldung und Session

Wie sich die Seite bei Apple, Google und `auth` anmeldet, steht in [authentication.md](authentication.md#anmeldeseite). Ob jemand angemeldet ist, weiß nur der Service `Session` (`src/app/session/session.ts`). Es gibt dafür weder Route noch Guard, `App` zeigt je Zustand etwas anderes, und die Adresse bleibt dabei stehen ([Entscheidungen](#entscheidungen)):

| Zustand | Anzeige |
| --- | --- |
| `restoring` | Hinweis, dass die Anmeldung geprüft wird |
| `unavailable` | „Murmli ist gerade nicht erreichbar.“ mit „Erneut versuchen“ |
| `signed-out` | Anmeldeseite (`sign-in/`), auch während einer laufenden Anmeldung, sie zeigt Fortschritt und Fehler |
| `signed-in` | Kopfzeile mit dem Menü des Kontos (Konto-ID, Abmelden), darunter je nach [Zugang](#zugang) die Seite zur Adresse oder etwas anderes |

- Start: Bis das JavaScript läuft, zeigt festes Markup in `src/index.html` dasselbe Bild wie der Zustand `restoring` in `app.html`, nur mit dem Text „Die Seite wird geladen.“. Angular ersetzt es beim Start. Beide müssen gleich aussehen, sonst springt die Anzeige: Wer den Zustand oder `ProgressMessage` ändert, ändert auch das Markup.
- Wiederherstellen: Beim Laden und nach jeder Anmeldung holt `restore()` ein JWT bei `auth` und die Konto-ID per `GET /v1/users/me`, das ein fehlendes Konto anlegt. Nur ein 401 von `GET /api/auth/token` heißt abgemeldet, alles andere ist ein Ausfall und führt zu `unavailable`. Einen Timeout gibt es wie in der App nicht ([app.md](app.md#entscheidungen)): Nimmt ein Dienst Verbindungen an, ohne zu antworten (lokal etwa nach `aspire resource auth stop`), bleibt die Seite beim Fortschritt stehen.
- Erneuern: `accessTokenInterceptor` hängt das JWT an jeden Aufruf unter `/v1/` der API. Läuft es in weniger als 60 Sekunden ab, gezählt ab Empfang statt nach der Uhr des Geräts, holt `Session` vorher ein neues, für gleichzeitige Aufrufe nur eines.
- Wiederholen: Lehnt die API einen Aufruf mit 401 ab, läuft er mit einem neuen JWT genau einmal erneut. Erst wenn auch `auth` mit 401 antwortet, ist die Session zu Ende, und die Anmeldeseite erscheint. Bei einem Ausfall scheitert nur der Aufruf, man bleibt angemeldet.
- Alle Tabs teilen sich das Cookie. Hat sich in einem anderen ein anderes Konto angemeldet, bemerkt `Session` das beim nächsten Erneuern und beginnt mit `restore()` von vorn, damit eine Seite nie Daten zweier Konten mischt.
- Abmelden wartet ein laufendes Erneuern ab, denn dessen Antwort kann das Cookie wieder setzen, und zählt erst mit der Bestätigung von `auth`: Löschen kann das Cookie nur der Server. Scheitert es, bleibt man angemeldet, und die Seite sagt das.

### Zugang

Ob das angemeldete Konto Zugang hat, weiß nur der Store `AdminAccess` (`src/app/session/admin-access.ts`). Er fragt nach jedem Wiederherstellen, also auch nach jeder Anmeldung, `GET /v1/admin/access` ([api.md](api.md#admin-bereich)). Auch hier bleibt die Adresse stehen, `App` zeigt je Zustand unter der Kopfzeile etwas anderes:

| Zustand | Anzeige |
| --- | --- |
| `checking` | Hinweis, dass der Zugang geprüft wird, die Seitenleiste hat schon ihren Platz, aber noch keine Seiten |
| `granted` | die Seite zur Adresse samt Seitenleiste und Pfad |
| `missing` | „Kein Zugang“ (`no-access/`): die Konto-ID zum Kopieren und „Erneut prüfen“ |
| `unavailable` | „Dein Zugang konnte nicht geprüft werden.“ mit „Erneut versuchen“ |

- Die Anzeige ist nur Bedienung, die Daten schützt allein die API: Sie prüft den Zugang bei jeder Anfrage.
- Entzug: `adminAccessInterceptor` achtet bei jedem Aufruf unter `/v1/admin/` auf 403 mit dem Problem-Typ `admin-access-missing` und wechselt dann zu „Kein Zugang“, welche Seite den Aufruf auch gemacht hat. Bis zum nächsten solchen Aufruf bleibt eine offene Seite stehen. Jede andere 403, etwa von einem Proxy, ist ein gewöhnlicher Fehler des Aufrufs, bei der Prüfung selbst also `unavailable`.
- „Erneut prüfen“ und „Erneut versuchen“ rufen `restore()` auf, statt nur den Zugang neu zu prüfen: Ein JWT überdauert die Löschung seines Kontos, und die Seite zeigte sonst weiter die Konto-ID eines gelöschten Kontos.

### Übersicht

Die Startseite zeigt auf einen Blick, ob bei den [Einstellungen](#einstellungen) und beim [Verbrauch der KI](#verbrauch-der-ki) etwas zu tun ist, und ändert selbst nichts. `start/` setzt sie nur aus Zusammenfassungen zusammen, die in ihren Features liegen: `settings/setting-summary/` und `ai-usage/ai-usage-summary/`.

- Einstellungen: ob alle gültig sind. Sonst steht dort, wie viele zu prüfen sind, mit Bezeichnung und dem Grund, „fehlt“ oder „ungültig“. Für diese gilt der Standard.
- KI: Kosten und Zahl der Antworten der letzten 30 Tage und von heute, darunter die Kosten je Tag als [Diagramm](#verbrauch-der-ki). Fehlen Preise, nennt die Karte die Modelle mit der Zahl ihrer Tage und verlinkt die [Preise der KI](#preise-der-ki). Ganz ohne Antworten steht statt des Diagramms „Kein Verbrauch in diesem Zeitraum.“
- Einen Zeitraum in der Adresse (`?von=…&bis=…`) gibt es nur beim [Verbrauch der KI](#verbrauch-der-ki), die Übersicht ignoriert ihn und zeigt immer die letzten 30 Tage. Ihr Verbrauch kommt deshalb aus einem eigenen Store (`ai-usage-summary-store.ts`), denn `AiUsageStore` liest den Zeitraum aus der Adresse.
- Einstellungen und Verbrauch laden unabhängig voneinander. Scheitert eines davon, bleibt das andere stehen, und der Button in der Karte lädt nur das Gescheiterte noch einmal.
- Jede der drei Karten mit einem Wert ist als Ganzes ein Link zu ihrer Seite: Das Pseudoelement des Links (`summary-link` in `src/styles.css`) bedeckt die Karte. Ein weiterer Link oder Button darin braucht `relative`, sonst ist er mit der Maus nicht erreichbar.

### Einstellungen

Die Seite `/einstellungen` zeigt jede Einstellung zu Abo und Credits und ändert sie ([#325](https://github.com/Murmli/MurmliV2/issues/325)). Was eine Änderung bewirkt, was danach noch zu tun ist und was im Protokoll steht, beschreibt [billing.md](billing.md#einen-wert-ändern), die Endpunkte [api.md](api.md#einstellungen).

- Einstellungen zum selben Thema, etwa Credits oder Abo-Teilung, stehen gemeinsam in einer Tabelle. Jede Zeile nennt Bezeichnung, technischen Namen, Erklärung, geltenden Wert und darunter den erlaubten Bereich. Eine Einstellung [je Produkt](billing.md#einstellungen-je-produkt) hat ihre eigene Tabelle: Bezeichnung und Erklärung stehen in deren Kopf, jede Zeile nennt eine Produkt-Id. Gilt der Standard, weil der Eintrag fehlt oder ungültig ist, sagt die Seite das und zeigt den ungültigen Text.
- Überschrift der Tabelle, Bezeichnung und Erklärung findet `setting-text.ts` über den Namen bis zum ersten Punkt. Eine Einstellung ohne Text steht mit ihrem technischen Namen unter „Weitere“. Repo und Bundle sind öffentlich, deshalb sagen die Texte nur, was in [billing.md](billing.md#einstellungen) steht.
- Art, Bereich und die Zeit, nach der eine Änderung spätestens überall gilt, kommen aus der API, keine Grenze steht im Code der Seite. Sie prüft die Eingabe damit vorab, maßgeblich ist die Prüfung der API.
- Die Eingabe folgt der Art: eine ganze Zahl, eine Dauer in Tagen, Stunden, Minuten und Sekunden oder Ja und Nein. Nur die Sekunden dürfen Nachkommastellen haben, mit Komma davor. Was nicht stimmt, meldet die Seite schon bei der Eingabe, nicht erst beim Speichern.
- Gespeichert wird erst, wenn die Person alten und neuen Wert bestätigt hat. Löscht ein kleinerer Wert Daten, warnt der Dialog davor, und der bestätigende Button ist rot. Einen Wert, der schon gilt, sendet die Seite nicht, außer der Eintrag fehlt oder ist ungültig. Dass er noch gilt, sagt sie erst, nachdem sie den aktuellen Wert geladen hat.
- Hat sich der Wert inzwischen geändert (409 `setting-changed` oder der eben geladene Wert), zeigt die Seite den aktuellen und lässt die Eingabe stehen. Gesendet wird sie erst, wenn die Person erneut speichert und bestätigt. Wer ihn geändert hat, sagt nur der Verlauf: Es kann auch das eigene Konto gewesen sein, in einem anderen Tab oder mit einem Speichern, dessen Ausgang unklar blieb.
- Scheitert das Speichern anders, kann der Wert trotzdem gespeichert sein, etwa wenn nur die Antwort verloren ging. Die Seite lädt deshalb den aktuellen Wert: Ist es der gesendete, meldet sie ihn als gespeichert, sonst das Speichern als fehlgeschlagen. Lässt er sich nicht laden, sagt sie, dass der Ausgang unklar ist.
- Den Verlauf lädt die Seite erst beim Aufklappen. Er nennt Zeitpunkt, alten und neuen Wert und den aktuellen Anzeigenamen, nach der Löschung des Kontos „Gelöschtes Konto“.
- Über den Einstellungen steht, dass nach dem Löschen der Datenbank wieder die Werte aus dem Secret `BILLING_DEFAULTS` gelten. Darunter bietet „Alle Werte für das Secret“, anfangs zugeklappt, alle geltenden Werte zum Kopieren an, als JSON in einer Zeile und jeden als Text. Was damit zu tun ist, steht in [billing.md](billing.md#einen-wert-ändern). Im JSON fehlen Standards für Einstellungen, die die laufende Version nicht kennt, und für Produkte, die erst seit dem letzten Deploy im Secret stehen.

### Verbrauch der KI

Die Seite `/ki-verbrauch` zeigt für einen Zeitraum die Zahl der Antworten des KI-Anbieters, Input- und Output-Tokens ([#326](https://github.com/Murmli/MurmliV2/issues/326)) und Kosten in US-Dollar ([#327](https://github.com/Murmli/MurmliV2/issues/327)): als Summe, als Verlauf je Tag und je Modell und Aktion. Was zählt und was fehlt, steht in [ai.md](ai.md#auswertung), wie die Kosten entstehen, in [ai.md](ai.md#preise-und-kosten), der Endpunkt in [api.md](api.md#verbrauch-der-ki).

- Der Zeitraum steht in der Adresse (`?von=2026-02-10&bis=2026-02-11`) und übersteht so Neuladen, Zurück und das Teilen des Links. Ohne ihn zeigt die Seite die letzten 30 Tage.
- Die Schnellauswahl bietet die letzten 7, 30 oder 90 Tage an und markiert davon den Zeitraum, den die Seite gerade zeigt. Bei jedem anderen ist nichts markiert.
- Welcher Tag heute ist, erfährt die Seite nur von der API, nie von der Uhr des Geräts. Sie ruft den Endpunkt deshalb immer auch ohne Zeitraum auf, steht einer in der Adresse, also zweimal. Scheitert nur der Aufruf ohne Zeitraum, bleibt der Verbrauch stehen, und statt der Schnellauswahl steht unter dem Zeitraum „Schnellauswahl erneut laden“. Bleibt die Seite offen, zählt sie ab dem Tag der ersten Antwort, bis man die Seite neu lädt oder erneut öffnet.
- Die Grenzen des Zeitraums prüft die Seite vorab (`period.ts`). Anders als die der Einstellungen liefert die API sie nicht, sie stehen auch im Code und in der Meldung der Seite. Die Meldung ist für jeden Grund dieselbe, auch für einen ungültigen Zeitraum in der Adresse und eine 400 der API (etwa für den 31.12.9999, den nur sie ablehnt).
- `DayChart` zeichnet einen Balken je Tag und nennt darüber immer einen Tag mit seinem Wert, anfangs den letzten. Dessen Balken ist dunkler, und sein Tag ist grau hinterlegt. Einen anderen wählt man mit Zeiger oder Finger im Diagramm oder mit dem Regler darunter. Alle Werte stehen außerdem in „Alle Tage als Tabelle“, anfangs zugeklappt.
- Kosten zeigt die Seite mit zwei bis vier Nachkommastellen (`ai-cost.ts`), sonst läsen sich kleine Beträge eines Tages wie 0. Was über 0, aber unter 0,0001 $ liegt, erscheint als „unter 0,0001 $“. Gerundet wird nur hier.
- Fehlt einem Teil der Antworten ein Preis, steht hinter den Kosten „(unvollständig)“, hinter denen der Summe stattdessen ein Warnsymbol mit „unvollständig“. Hat keine einen, steht anstelle der Kosten nur „Preis fehlt“, nie 0. Ist die Summe des Zeitraums unvollständig, nennt die Seite die betroffenen Modelle mit der Zahl ihrer Tage und verlinkt die [Preise der KI](#preise-der-ki).
- Im Verlauf der Kosten hinterlegt `DayChart` die Tage mit unvollständigen Kosten hellgrau und erklärt das darunter. Ihr Balken ist nur grau umrandet, auch am gewählten Tag: Gefüllt sähe er aus wie ein vollständiger. Ein Tag, an dem jeder Antwort der Preis fehlt, ist hinterlegt und hat keinen Balken.
- Die Namen der Aktionen stehen in `shared/ai-action-text.ts`. Ohne Namen erscheint die Kennung.
- Unter jedem Tag mit Verbrauch stehen in der Tabelle die Werte je Modell und Aktion.

### Preise der KI

Auf der Seite `/ki-preise` legen freigeschaltete Konten die Preise der Modelle an, korrigieren und löschen sie ([#327](https://github.com/Murmli/MurmliV2/issues/327)). Was ein Preis bewirkt und was im Protokoll steht, beschreibt [ai.md](ai.md#preise-und-kosten), die Endpunkte [api.md](api.md#preise-der-ki).

- Jedes Modell hat eine eigene Tabelle mit seinen Preisen, der neueste Tag zuerst. Der heute geltende trägt „Gilt heute“. Ein Modell, dessen letzter Preis gelöscht ist, bleibt mit seinem Verlauf stehen.
- Welcher Tag heute ist, sagt auch hier nur die API: Es ist `to` in der Antwort auf `GET /v1/admin/ai/usage` ohne Zeitraum. Scheitert der Aufruf, ist kein Preis markiert, und die Seite bietet „Heutigen Tag erneut laden“ an.
- Die Seite verlinkt die [Preisliste von Anthropic](https://platform.claude.com/docs/de/about-claude/pricing) und am Feld für das Modell auch die [Modellübersicht von Anthropic](https://platform.claude.com/docs/de/models/overview), beide in einem neuen Tab und ohne Referrer, damit Anthropic die Adresse des Admin-Bereichs nicht erfährt. Eingetragen werden die Preise trotzdem von Hand, denn Anthropic bietet dafür keinen Endpunkt (Stand 2026-12-26).
- Ist für alle Aktionen zusammen nur ein [Modell](#modelle-der-ki) eingestellt, steht es beim Anlegen schon im Feld. Jedes eingestellte und jedes, das schon geantwortet hat, übernimmt ein Klick auf seine Kennung unter dem Feld ([Entscheidungen](#entscheidungen)), jedes andere lässt sich eintippen. Ein Hinweis am Feld verlangt genau die Kennung aus den Antworten des Anbieters und sagt, wo sie steht: nach der ersten Antwort unter dem Feld und im [Verbrauch der KI](#verbrauch-der-ki), vorher in der Modellübersicht in der Zeile „Claude API ID“. Hat die eingetragene Kennung noch nicht geantwortet, steht das dabei, speichern lässt sie sich trotzdem. Beim Korrigieren steht das Modell fest.
- Beträge liest `ai-model-price-value.ts` mit Komma oder Punkt vor den Nachkommastellen. Einen Punkt, der auch Tausender trennen könnte (`1.234`), lehnt es ab ([Entscheidungen](#entscheidungen)), ebenso negative Beträge und mehr als sechs Nachkommastellen. Ein Trennzeichen am Ende stört nicht (`12,` ist 12), sonst erschiene auf dem Weg zu `12,5` eine Meldung. Den höchsten Betrag und die Länge des Modells prüft nur die API.
- Was an Modell und Beträgen nicht stimmt, meldet die Seite schon bei der Eingabe, einen fehlenden Tag erst beim Speichern: Ein halb getipptes Jahr zeigte sonst bei jeder Taste eine Meldung.
- Gespeichert und gelöscht wird erst, wenn die Person alten und neuen Stand bestätigt hat. Beim Löschen warnt der Dialog, dass die Tage dieses Preises danach mit dem älteren zählen oder ohne ihn unvollständig sind.
- Hat inzwischen jemand den Preis geändert oder gelöscht (409 `ai-model-price-changed`, 404 `ai-model-price-not-found`), lädt die Seite die Preise neu, nennt den aktuellen Stand und lässt die Eingabe stehen. Das Formular steht deshalb unter der Tabelle und nicht wie bei den Einstellungen direkt unter der Zeile: Sie verschwindet mit dem gelöschten Preis. Erst ein erneutes Speichern mit neuer Bestätigung setzt auf dem aktuellen Stand auf, nach einem gelöschten Preis legt es einen neuen an. Ein geänderter Preis wird nicht gelöscht, die Person entscheidet neu.
- Ist der Tag schon belegt (409 `ai-model-price-exists`), sagt die Seite das und lässt die Eingabe stehen. Erkennt sie es selbst oder ist der Preis schon genau so eingetragen, vergleicht sie vor der Ablehnung mit neu geladenen Preisen: Ihr Stand kann älter sein.
- Scheitert eine Änderung anders als mit 400, kann sie trotzdem gespeichert sein, etwa wenn nur die Antwort verloren ging. Die Seite lädt deshalb die Preise neu und meldet nur dann einen Fehler, wenn der gesendete Stand fehlt oder der zu löschende Preis unverändert da ist. Lassen sie sich nicht laden, sagt sie, dass der Ausgang unklar ist, bis „Preise neu laden“ gelingt.
- Gelingt „Preise neu laden“ nach einer gescheiterten Änderung, bleibt keine Meldung stehen, die dem geladenen Stand widerspricht, und ein erneutes Speichern setzt auf ihm auf. Einen Konflikt nennt die Seite dann mit dem aktuellen Stand, nach unklarem Ausgang nur, dass der Preis gelöscht ist. Lädt stattdessen die Änderung eines anderen Preises die Liste neu, nennt sie auch dann den aktuellen Stand, wenn inzwischen jemand anderes den Preis geändert hat: Danach gefragt hat die Person nicht.
- Den Verlauf bekommt `ChangeHistory` direkt aus der Liste der Preise, jeder Eintrag nennt „Angelegt“, „Korrigiert“ oder „Gelöscht“.

### Modelle der KI

Auf der Seite `/ki-modelle` legen freigeschaltete Konten für jede Aktion der KI das Modell fest ([#384](https://github.com/Murmli/MurmliV2/issues/384)). Was eine Änderung bewirkt, was danach noch zu tun ist und was im Protokoll steht, beschreibt [ai.md](ai.md#modell-wechseln), die Endpunkte [api.md](api.md#modelle-der-ki).

- Jede Aktion, die die API kennt, hat eine Zeile mit Kennung und Anbieter ihres Modells, auch eine ohne Modell („Kein Modell eingetragen“). Den Namen der Aktion findet `shared/ai-action-text.ts`, den des Anbieters `shared/ai-provider-text.ts`, ohne Namen erscheint ihre Kennung.
- Zum Ändern wählt die Person den Anbieter und tippt die Kennung des Modells ein. Am Feld verlinkt die Seite die [Modellübersicht von Anthropic](https://platform.claude.com/docs/de/models/overview), wie bei den [Preisen](#preise-der-ki) in einem neuen Tab und ohne Referrer.
- Was an der Kennung nicht stimmt, meldet die Seite schon bei der Eingabe, eine von Anfang an leere erst beim Speichern. Die Grenzen liefert die API nicht, sie stehen auch in `ai-model-value.ts`, maßgeblich ist die Prüfung der API. Eine Kennung mit `sk-ant-` darin ist nicht erlaubt: Tabelle und Verlauf zeigen sie ganz.
- Gesendet wird erst, wenn die Person Aktion, altes und neues Modell bestätigt hat. Die API speichert ein Modell erst, wenn es im Test kann, was die Aktion braucht. Sonst nennt die Seite den Grund und lässt die Eingabe stehen.
- Ein Modell, das schon eingetragen ist, sendet die Seite nicht. Dass es noch eingetragen ist, sagt sie erst, nachdem sie die Modelle neu geladen hat.
- Hat inzwischen jemand das Modell der Aktion geändert (409 `ai-model-changed` oder das eben geladene Modell), nennt die Seite das aktuelle und lässt die Eingabe stehen. Gesendet wird sie erst, wenn die Person erneut speichert und bestätigt. Aktionen sind voneinander unabhängig: Mehrere lassen sich gleichzeitig ändern, und lädt die Änderung der einen die Modelle neu, bleibt die Eingabe zur anderen stehen.
- Scheitert eine Änderung anders, kann sie trotzdem gespeichert sein, etwa wenn nur die Antwort verloren ging. Die Seite lädt deshalb die Modelle neu: Hat die Aktion jetzt das gesendete, meldet sie es als gespeichert, sonst das Speichern als fehlgeschlagen. Lassen sich die Modelle nicht laden, sagt sie, dass der Ausgang unklar ist, bis „Modelle neu laden“ gelingt.
- Steht die Meldung zu einer gescheiterten Änderung außerhalb des sichtbaren Bereichs, scrollt die Seite zu ihr.
- Den Verlauf bekommt `ChangeHistory` je Aktion aus der Liste der Modelle.

### Schlüssel der KI

Auf der Seite `/ki-schluessel` legen freigeschaltete Konten die Schlüssel für den KI-Anbieter an, entfernen sie und ändern ihre Reihenfolge ([#383](https://github.com/Murmli/MurmliV2/issues/383)). Was eine Änderung bewirkt, was danach noch zu tun ist und was im Protokoll steht, beschreibt [ai.md](ai.md#schlüssel-ändern), die Endpunkte [api.md](api.md#schlüssel-der-ki).

- Jeder Anbieter hat eine eigene Tabelle, auch ohne Schlüssel. Sie zeigt die Schlüssel in der Reihenfolge, in der Murmli sie nutzt, mit Position, Name und den letzten vier Zeichen. Den Namen des Anbieters findet `shared/ai-provider-text.ts`, ohne Namen erscheint seine Kennung.
- Einen Schlüssel, den das jetzige Zertifikat nicht entschlüsseln kann, kennzeichnet die Seite mit „Nicht lesbar“, darüber steht eine Warnung. Entfernen und verschieben lässt er sich wie jeder andere.
- Der ganze Schlüssel steht nur im Formular und im Body des einen Aufrufs, der ihn testet und speichert, nie in einem Store, einem Dialog, einer Meldung oder einer Adresse. Nach dem Speichern, dem Abbrechen und dem Verlassen der Seite ist er weg. Sein Feld ist maskiert, aber kein Passwortfeld ([Entscheidungen](#entscheidungen)).
- Was an Name und Schlüssel nicht stimmt, meldet die Seite schon bei der Eingabe. Die Grenzen liefert die API nicht, sie stehen auch in `ai-key-value.ts`, maßgeblich ist die Prüfung der API. Ein Name mit dem Schlüssel oder mit `sk-ant-` darin ist nicht erlaubt: Tabelle und Verlauf zeigen ihn ganz.
- Gesendet wird erst, wenn die Person bestätigt hat. Beim Anlegen nennt der Dialog vom Schlüssel nur die letzten vier Zeichen, beim Verschieben zeigt er die Reihenfolge davor und danach. Beim Entfernen sagt er, dass sich der Schlüssel nur mit seinem ganzen Text wieder anlegen lässt, und beim letzten zusätzlich, dass Murmli die KI danach nicht nutzen kann.
- Einen neuen Schlüssel speichert die API erst, wenn der Anbieter ihn in einem Test angenommen hat. Sonst nennt die Seite den Grund und lässt die Eingabe stehen.
- Jede Änderung nennt der API alle Schlüssel des Anbieters, wie die Person sie gesehen hat. Sind es inzwischen andere (409 `ai-keys-changed`), zeigt die Seite den aktuellen Stand, und die Person entscheidet neu. Damit sich die eigenen Änderungen nicht gegenseitig ablehnen, läuft immer nur eine, und solange das Formular offen ist, fehlen die Buttons in den Tabellen.
- Scheitert eine Änderung anders, kann sie trotzdem gespeichert sein, etwa wenn nur die Antwort verloren ging. Die Seite lädt deshalb die Schlüssel neu. Gespeichert ist die Änderung, wenn es einen neuen Schlüssel mit demselben Namen und denselben letzten Zeichen gibt, die Reihenfolge die neue ist oder der zu entfernende fehlt, sonst meldet die Seite einen Fehler. Lassen sich die Schlüssel nicht laden, sagt sie, dass der Ausgang unklar ist, bis „Schlüssel neu laden“ gelingt. Die Seite selbst neu zu laden, verlangt sie nicht, denn dabei ginge die Eingabe verloren.
- Steht die Meldung zu einer gescheiterten Änderung außerhalb des sichtbaren Bereichs, scrollt die Seite zu ihr.
- Nach dem Verschieben bleibt der Fokus auf dem Button. Ist dieser mit der neuen Position oder dem entfernten Schlüssel verschwunden, geht der Fokus auf die Überschrift der Seite.
- Den Verlauf bekommt `ChangeHistory` je Anbieter aus der Liste der Schlüssel. Jeder Eintrag nennt „Angelegt“, „Verschoben“ oder „Entfernt“ mit Name und letzten Zeichen, darunter die Position davor und danach.

### User

Der Einstieg zu allem, was ein einzelnes Konto betrifft ([#486](https://github.com/Murmli/MurmliV2/issues/486)). Auf der Seite `/user` suchen freigeschaltete Konten ein Konto. Dessen Seite `/user/<Konto-ID>` zeigt Anzeigename, Konto-ID und den Tag der Anlage und führt zu den Unterseiten [Credits](#credits-korrigieren) und [Rolle](#rolle). Die Suche beschreibt [api.md](api.md#korrekturen-von-credits).

- Gesucht wird nach einem Teil des Anzeigenamens oder der ganzen Konto-ID, „Mein Konto“ führt ohne Suche zum eigenen. Anzeigenamen sind nicht eindeutig, jeder Treffer nennt deshalb auch Konto-ID, Tag der Anlage und Kontostand. Gibt es mehr Treffer, als die API liefert, bittet die Seite, die Suche einzugrenzen.
- Eine ganze Konto-ID mit ihren Bindestrichen öffnet das Konto direkt, in anderer Schreibweise erscheint es als Treffer.
- Unter der Suche stehen alle Konten mit [Zugang](#zugang), auch das eigene, mit Anzeigename und Konto-ID ([#488](https://github.com/Murmli/MurmliV2/issues/488)), ein Eintrag öffnet das Konto. Die Liste lädt bei jedem Besuch neu und unabhängig von der Suche: Scheitert sie, holt „Liste erneut laden“ nur sie noch einmal.
- Jedes Konto und jede Unterseite hat eine eigene Adresse, der Suchbegriff steht in keiner ([Entscheidungen](#entscheidungen)). Sie übersteht das Neuladen, und die Treffer lassen sich als Links auch in einem neuen Tab öffnen. Steht hinter `/user/` keine UUID oder hinter der ID keine bekannte Unterseite, erscheint „Seite nicht gefunden“.
- Um welches Konto es geht, steht über jeder Unterseite. E-Mail-Adresse und Listen eines Kontos zeigt der Bereich nicht.
- `AccountStore` lädt das Konto über die Suche nach seiner ID. Erst wenn es da ist, erscheinen die Links zu den Unterseiten und die Unterseite der Adresse, sie nimmt es aus diesem Store ([Entscheidungen](#entscheidungen)). Was sie Neues über das Konto erfährt, schreibt sie dorthin, aber nur, solange sie offen ist: Eine späte Antwort ersetzte sonst den neueren Stand, den die nächste Unterseite schon zeigt. Nur dass das Konto verschwunden ist, gilt auch danach.
- Gibt es zu der ID kein Konto, sagt die Seite das und dass ein Konto erst mit der ersten Anmeldung entsteht. Dieselbe Meldung ersetzt eine offene Unterseite, sobald deren Aufruf ergibt, dass das Konto verschwunden ist.
- Nach der Rückkehr von einem Konto stehen Suchbegriff und Treffer der letzten Suche sofort wieder da, und die Seite sucht erneut, denn der Kontostand kann sich geändert haben. Eine Konto-ID, die ihr Konto direkt geöffnet hat, zählt nicht als Suche: Das Feld zeigt danach den Suchbegriff von davor oder ist leer. Suchbegriff und Treffer liegen nur im Speicher (`AccountSearchStore`) und sind weg, sobald man „User“ verlässt, die Seite neu lädt oder die Session endet.

### Credits korrigieren

Auf der Unterseite `/user/<Konto-ID>/credits` eines [Kontos](#user) sehen freigeschaltete Konten seinen Kontostand und die bisherigen Korrekturen und schreiben ihm Credits gut oder ziehen welche ab ([#328](https://github.com/Murmli/MurmliV2/issues/328)). Was eine Korrektur bewirkt, beschreibt [billing.md](billing.md#korrekturen), die Endpunkte [api.md](api.md#korrekturen-von-credits).

- Gezeigt und korrigiert wird immer der eigene Kontostand. Bezahlt gerade ein anderes Konto, sagt die Seite, dass eine Korrektur erst nach dem Ende der Mitgliedschaft in der Abo-Teilung wirkt. Ist das Konto nach einer Erstattung gesperrt, sagt sie das, und das Formular fehlt.
- Gutschrift oder Abzug wählt die Person ausdrücklich, keines von beiden ist vorausgewählt. Die Menge ist eine ganze Zahl über 0, eingefügt auch mit Punkten zwischen den Tausendern. Was an Menge und Begründung nicht stimmt, meldet die Seite schon bei der Eingabe, eine fehlende Wahl zwischen Gutschrift und Abzug erst beim Absenden. Die Grenzen liefert die API nicht, die der Menge stehen auch in `credit-correction-value.ts`, die der Begründung in `shared/reason.ts`. Maßgeblich ist die Prüfung der API.
- Gebucht wird erst, wenn die Person Konto, Art, Menge, Begründung und den Kontostand davor und danach bestätigt hat.
- Vor der Bestätigung lädt die Seite das Konto neu: Ihr Stand kann älter sein, der Dialog nennt den Kontostand von jetzt. Gelingt das nicht, bucht sie nichts. Einen Abzug, den er nicht deckt, lehnt sie ab. Lehnt ihn erst die API ab (409 `credit-balance-insufficient`), zeigt sie den Kontostand aus der Antwort. Die Eingabe bleibt jedes Mal stehen.
- Ist das Konto inzwischen gesperrt (409 `credit-balance-locked`) oder verschwunden (404 `account-not-found`, 410 `account-gone`), sagt die Seite das, und das Formular entfällt.
- Als Ablehnung gelten nur die Problem-Typen oben und 400 `invalid-request`. Kommt keine Antwort oder eine andere, neben einer 5xx auch 401, 408, 429 oder eine 400 ohne Problem-Typ, kann die Korrektur gebucht sein, schon durch einen früheren Versuch: Die Seite sagt, dass der Ausgang unklar ist, und lädt das Konto neu. Schickt die Person dieselbe Menge und Begründung noch einmal ab, geht sie unter derselben Vorgangs-ID hinaus und wird höchstens einmal gebucht, auch wenn dazwischen eine andere Korrektur hinausging. Der Dialog zeigt dann den Kontostand von vor dem ersten Versuch, denn der aktuelle kann sie schon enthalten. Das gilt nur, solange die Unterseite geöffnet bleibt. Danach zeigt nur noch der Verlauf, ob die erste gebucht ist, und eine, die beim erneuten Öffnen oder Neuladen noch läuft, fehlt dort bis zu einem späteren Laden: Wer sie bis dahin noch einmal eingibt, bucht sie doppelt. Eine geänderte Eingabe ist eine neue Korrektur mit neuer ID, ebenso jede nach einer Ablehnung.
- Läuft eine Korrektur noch oder ist ihr Ausgang unklar, fragt die Unterseite nach, bevor man sie innerhalb des Bereichs verlässt, auch mit „Zurück“ im Browser ([Entscheidungen](#entscheidungen)). Neuladen, das Schließen des Tabs, Abmelden und das Ende der Session verlassen sie ohne Rückfrage.
- Den Verlauf bekommt `ChangeHistory` aus der Antwort zum Konto, er lässt sich nicht zuklappen. Jeder Eintrag nennt die Menge mit Vorzeichen, die Begründung, den Zeitpunkt und den aktuellen Anzeigenamen dessen, der korrigiert hat, nach der Löschung seines Kontos „Gelöschtes Konto“.

### Rolle

Auf der Unterseite `/user/<Konto-ID>/rolle` eines [Kontos](#user) sehen freigeschaltete Konten, ob es die Rolle `admin` und damit [Zugang](#zugang) hat, und vergeben oder entziehen sie ([#488](https://github.com/Murmli/MurmliV2/issues/488)). Was für die Rolle gilt, beschreibt [authentication.md](authentication.md#zugang-zum-admin-bereich), die Endpunkte [api.md](api.md#rolle-admin).

- Gespeichert wird erst, wenn die Person bestätigt hat. Der Dialog nennt Anzeigename und ganze Konto-ID, beim Vergeben auch, dass die Person danach alles im Admin-Bereich darf. Beim Entziehen sagen Seite und Dialog, dass eine Person auf der [Liste der Umgebung](authentication.md#liste-der-umgebung) die Rolle mit einem neuen Konto wieder bekommt.
- Beim eigenen Konto fehlt der Button, und die Seite sagt, warum.
- Nach jeder Änderung lädt die Seite den Stand neu. Hat sich die Rolle inzwischen geändert (409 `admin-role-changed`), entscheidet die Person auf dem aktuellen Stand neu. Wer sie geändert hat, sagt nur der Verlauf: Es kann auch das eigene Konto gewesen sein, in einem anderen Tab.
- Gibt es das Konto bei der Änderung nicht mehr (404 `account-not-found`), sagt die Seite nur noch das.
- Scheitert eine Änderung anders, kann sie trotzdem gespeichert sein, etwa wenn nur die Antwort verloren ging. Hat das Konto nach dem Neuladen den gewünschten Stand, meldet die Seite ihn als gespeichert, sonst das Speichern als fehlgeschlagen.
- Scheitert das Neuladen, fehlt der Button für die nächste Änderung, bis „Stand neu laden“ gelingt. Die API erfährt nur den gewünschten Stand: Eine Entscheidung auf einem alten könnte aufheben, was inzwischen jemand anderes geändert hat.
- Den Verlauf bekommt `ChangeHistory` aus der Antwort zur Rolle, er lässt sich nicht zuklappen. Was direkt in der Datenbank oder über die Liste der Umgebung geschah, fehlt darin, die Seite sagt das: Sein neuester Eintrag kann deshalb dem Stand widersprechen.

## Adressen

| Umgebung | Adresse |
| --- | --- |
| lokal (`aspire run`) | `http://localhost:5022`, fest |
| Dev | `https://admin.dev.murmli.de` |

## Sicherheit

- nginx setzt an jeder Antwort, auch an 404, die CSP `default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src <API_ORIGIN> <AUTH_ORIGIN>; base-uri 'self'; form-action 'none'; frame-ancestors 'none'`, ergänzt nur um die [Quellen von Apple und Google](#quellen-von-apple-und-google). Sie erlaubt sonst Skripte nur aus eigenen Dateien, Styles und Bilder aus eigenen Dateien und direkt in der Seite (`<style>`, `style`-Attribute, `data:`), Verbindungen nur zu API und Anmeldedienst der Umgebung und kein Einbetten in andere Seiten ([Entscheidungen](#entscheidungen)). `base-uri` ist `'self'` statt `'none'`, weil Angular `<base href="/">` braucht.
- Ein Verstoß gegen die CSP bricht keinen Build, der Browser blockiert ihn erst beim Anzeigen und nennt ihn nur in der Konsole, etwa ein Inline-Skript, eine Schrift als `data:` oder einen Aufruf bei einem fremden Server.
- `Referrer-Policy: strict-origin-when-cross-origin`, denn Google prüft beim Button, auf welcher Adresse er steht. Mit `no-referrer` wie bei der Website antwortet es auf den Button mit 400.
- `Cross-Origin-Opener-Policy: same-origin-allow-popups` trennt die Seite von fremden Fenstern, die sie öffnen, aber nicht von ihren eigenen Popups. Mit `same-origin` käme das Ergebnis der Anmeldung nie an: Apple meldete sofort einen Abbruch, Google gar nichts.
- Dazu kommen `X-Content-Type-Options: nosniff` und `X-Robots-Tag: noindex`. Mit `add_header_inherit merge` (ab nginx 1.29.3) behalten Locations mit eigenen Headern alle diese Header.
- Das JWT liegt nur im Speicher der Seite, nie in `localStorage`, `sessionStorage`, einem Cookie oder einem Log. Neuladen und Schließen des Browsers übersteht nur die Session im `HttpOnly`-Cookie von `auth`, das kein Skript lesen kann ([authentication.md](authentication.md#anmeldung-im-browser)).
- Keine Access-Logs (`access_log off`), deshalb keine IP-Adressen in den Logs.

### Quellen von Apple und Google

Von fremden Servern kommt nur, was Apple und Google für die Anmeldung brauchen, sonst nichts: keine Schriften, Bilder, Skripte oder Analytics, kein Tracking.

| Direktive | Quelle | Wofür |
| --- | --- | --- |
| `script-src` | `https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/de_DE/appleid.auth.js` | Skript von Apple, mehr lädt Apple nicht in die Seite |
| `script-src` | `https://accounts.google.com/gsi/client` | Skript von Google (Google Identity Services) |
| `style-src` | `https://accounts.google.com/gsi/style` | Stylesheet, das Googles Skript einbindet. `'unsafe-inline'` deckt keine Dateien fremder Server ab. |
| `frame-src` | `https://accounts.google.com/gsi/` | Googles Button, ein iframe |
| `connect-src` | `https://accounts.google.com/gsi/` | Aufrufe von Googles Skript. Google verlangt diese übergeordnete Adresse statt einzelner darunter. |

- Die Popups beider Anbieter sind eigene Fenster, für sie gilt die CSP nicht.
- Die CSP steht an jeder Antwort, die Beschränkung auf die Anmeldeseite leistet der Code: `IdentityProviders` lädt die Skripte erst, wenn die Anmeldeseite erscheint. Wer beim Laden noch angemeldet ist, ruft weder Apple noch Google auf.
- Googles Skript setzt unter der Adresse des Admin-Bereichs das Cookie `g_state` und meldet Ereignisse an `https://accounts.google.com/gsi/log`.
- Steht die Anmeldeseite unter der Adresse eines Kontos, erfahren Apple und Google nur den Origin, nie den Pfad mit der Konto-ID (Stand 2026-12-26). Googles Skript enthält aber Code, der den Pfad meldete, wenn sein Button mit FedCM scheiterte, auch deshalb bleibt `use_fedcm_for_button` weg. Schaltet Google FedCM selbst ein, gilt das erneut zu prüfen ([Entscheidungen](#entscheidungen)).

### Meldungen in der Konsole

Jede Meldung zur CSP aus `nginx.conf` ist ein Fehler. Auf der Anmeldeseite erwartet und hingenommen sind nur (Chromium, Stand 2026-12-26):

- Einmal 401 für `GET /api/auth/token`: So erfährt die Seite, dass niemand angemeldet ist.
- 403 mit „[GSI_LOGGER]: The given client ID is not found.“ nur mit einer erfundenen Client-ID (`npm start`), mit „[GSI_LOGGER]: The given origin is not allowed for the given client ID.“ nur, solange die Adresse bei Google fehlt ([authentication.md](authentication.md#anmeldeseite)). In Dev ist beides ein Fehler der Einrichtung.
- Gelegentlich eine Info-Meldung zu einer CSP von Google, die nur meldet und nichts blockiert (Report-Only, `frame-ancestors 'self'` für `accounts.google.com`): Sie betrifft nur den Button von Google, nicht die CSP aus `nginx.conf`.

Auf der Seite „Kein Zugang“ kommt je Prüfung einmal 403 für `GET /v1/admin/access` dazu und, wenn der Zugang mitten in der Session verloren geht, 403 für den abgelehnten Aufruf selbst. Lehnt die API so eine Änderung ab, kommt 403 noch einmal für das Neuladen danach. Geht der Zugang erst verloren, während sie die Rolle eines anderen Kontos ändert, kommt für die Änderung 409, bei gelöschtem eigenem Konto 410, und 403 nur für das Neuladen. Verschwindet ein Konto, während seine Seite offen ist, kommt einmal 404 für `POST /v1/admin/accounts/credits`, `POST /v1/admin/accounts/credit-corrections`, `POST /v1/admin/accounts/admin-role` oder `POST /v1/admin/accounts/admin-role-changes`, beim eigenen Konto 410. Nimmt der KI-Anbieter einen neuen Schlüssel im Test nicht an, kommt einmal 400 für `POST /v1/admin/ai/keys`, besteht ein Modell den Test nicht, einmal 400 für `PUT /v1/admin/ai/models/<Aktion>`. Ist der Anbieter nicht erreichbar, kommt stattdessen 502. Hat sich der Stand geändert, seit die Seite ihn geladen hat, kommt einmal 409 für die eigene Änderung, bei einem inzwischen gelöschten Preis 404.

## Auslieferung und Werte

`AddAdmin` in `Admin/Extensions.cs` des AppHost baut das Image aus `src/admin/Dockerfile` mit fünf Build-Argumenten:

| Build-Argument | Herkunft |
| --- | --- |
| `API_ORIGIN` | `GetPublicUrl()` von `api`: lokal `http://localhost:5020`, in Dev `https://api.dev.murmli.de` |
| `AUTH_ORIGIN` | `GetPublicUrl()` von `auth`: lokal `http://localhost:5021`, in Dev `https://id.dev.murmli.de` |
| `APPLE_SERVICES_ID` | `Apple:ServicesId` aus den appsettings des AppHost, derselbe Wert wie für `auth` |
| `GOOGLE_WEB_CLIENT_ID` | `Google:WebClientId` aus den appsettings des AppHost, derselbe Wert wie für `auth` |
| `TEST_USER_SIGN_IN` | `true` nur im Run-Mode, sonst übergibt `AddAdmin` es nicht, und es gilt `false` aus dem `Dockerfile` |

Alle fünf setzt `ng build --define` fest in das JavaScript ein, die beiden Adressen `envsubst` zusätzlich in `connect-src` der `nginx.conf`. Damit sind sie öffentlich, keiner ist ein Geheimnis. Fehlt eines der ersten vier, bricht der Bau ab. Der Code liest sie über `CONFIGURATION` (`src/app/configuration.ts`), nur `sign-in.ts` liest `TEST_USER_SIGN_IN` einmal direkt: So entfernt der Bundler das Formular des Test-Nutzers aus jedem Build ohne ihn.

In Azure läuft der Admin-Bereich als Container App mit 0 bis 1 Replikaten, 0,25 CPU und 0,5 Gi Speicher, den Health-Check auf `/` gibt es nur lokal. `aspire run` und `dotnet test` bauen das Image lokal.

- Umgekehrt gibt `AddAdmin` die Adresse des Admin-Bereichs an `auth` und `api`: Beide lassen Browser nur von dort zu ([authentication.md](authentication.md#anmeldung-im-browser)), lokal also nur von `http://localhost:5022` ([Entwicklung](#entwicklung)).
- Ein Pfad ohne Dateiendung liefert immer die `index.html`, so lassen sich Unterseiten direkt aufrufen und neu laden. Eine fehlende Datei antwortet mit 404.
- JavaScript und Stylesheets mit Hash im Namen darf der Browser ein Jahr behalten (`immutable`), alles andere prüft er bei jedem Aufruf neu (`no-cache`).
- nginx komprimiert HTML, JavaScript, Stylesheets und SVG mit gzip.
- Nach einem Deploy gibt es die Dateien des vorigen Builds nicht mehr. Ein offener Tab bekäme für einen erst dann nachgeladenen Chunk 404, deshalb lädt die App alles beim Start, auch alle Routen, und nutzt kein `@defer`.

## Lokal prüfen

In `src/admin` mit Node aus `.nvmrc`, die Build-Argumente braucht davon nichts:

```bash
npm ci
npm run check
npm test
npm run build
```

Den Container baut und startet `aspire run` unter `http://localhost:5022`. Dort in headless Chromium mit dem [Test-Nutzer](authentication.md#nutzer-anlegen) anmelden, die geänderten Seiten öffnen, neu laden, abmelden und in der Konsole nach anderen als den [erwarteten Meldungen](#meldungen-in-der-konsole) suchen. Die Tests über den AppHost sehen nur die Header, nicht, was der Browser blockiert.

Der Test-Nutzer hat [Zugang](#zugang) von selbst. Die Seite „Kein Zugang“ erscheint mit jedem anderen lokalen Konto, das wie in [sync.md](sync.md#abgleich-lokal-ausprobieren) angelegt ist und sich im selben Formular anmeldet. An einem solchen lässt sich auch die [Rolle](#rolle) ausprobieren, am eigenen lässt sie sich nicht ändern.

Die [Einstellungen](#einstellungen) lassen sich lokal frei ändern: Ihre Werte sind erfunden, und die Datenbank beginnt bei jedem Start leer. Welche je Produkt gibt es dort nur mit einem eigenen User-Secret ([billing.md](billing.md#revenuecat-lokal)).

Der [Verbrauch der KI](#verbrauch-der-ki) besteht lokal aus Nullen, bis ein Aufruf der KI gelungen ist, und mit erfundenen Schlüsseln ([ai.md](ai.md#einstellungen)) gelingt keiner. Für andere Zahlen erfundene Zeilen per SQL in `ai.usages` der lokalen Datenbank anlegen. Für Kosten dazu erfundene [Preise](#preise-der-ki) auf der Seite eintragen, mit der Kennung des Modells aus diesen Zeilen.

Die [Modelle der KI](#modelle-der-ki) zeigen lokal einen erfundenen Startwert ([ai.md](ai.md#einstellungen)), ohne ihn „Kein Modell eingetragen“. Beim Ändern ist mit erfundenen Schlüsseln und Modellen nur die Ablehnung zu sehen, denn auch lokal fragt der Test den echten Anbieter. Mit einem echten Modell kostet er Tokens, eines einzutragen macht nur ein Mensch.

Die [Schlüssel der KI](#schlüssel-der-ki) lassen sich lokal mit erfundenen Startwerten ([ai.md](ai.md#einstellungen)) ansehen, verschieben und entfernen. Beim Anlegen ist mit einem erfundenen Schlüssel nur die Ablehnung zu sehen, denn auch lokal fragt der Test den echten Anbieter. Einen echten trägt nur ein Mensch ein.

[Credits korrigieren](#credits-korrigieren) lässt sich lokal an jedem Konto frei ausprobieren, am schnellsten unter `/user` über „Mein Konto“ am eigenen.

Nur das Image prüfen, ohne Backend, unter `http://localhost:8080`:

```bash
docker build -t murmli-admin --build-arg API_ORIGIN=http://localhost:5020 --build-arg AUTH_ORIGIN=http://localhost:5021 --build-arg APPLE_SERVICES_ID=de.example.admin --build-arg GOOGLE_WEB_CLIENT_ID=example.apps.googleusercontent.com .
docker run --rm -p 8080:8080 murmli-admin
```

Dort erscheint nur „Murmli ist gerade nicht erreichbar.“, auch neben `aspire run`, denn `auth` und API lassen Browser nur von `http://localhost:5022` zu.

## Entwicklung

`npm start` in `src/admin` startet `ng serve` unter `http://localhost:4200` und lädt die Seite bei jeder Änderung neu. Das Backend kommt aus einem laufenden `aspire run`.

- Die Adressen von API und `auth` sind dort leer, die Seite ruft also sich selbst auf. `proxy.conf.json` leitet `/v1` an die API und `/api/auth` an `auth` weiter und setzt `Origin` auf `http://localhost:5022`, die einzige Adresse, die beide zulassen.
- Angemeldet wird der [Test-Nutzer](authentication.md#nutzer-anlegen) mit E-Mail und Passwort, das Formular ersetzt lokal den Button von Apple. Google geht lokal nur im Container unter `http://localhost:5022`: Port 4200 ist bei Google nicht eingetragen, und `angular.json` nennt eine erfundene Client-ID. An der Stelle des Buttons bleibt deshalb der Platzhalter stehen, den Google zuerst zeichnet, und ein Klick darauf führt zu einer Fehlerseite von Google.
- Die Werte aus `angular.json` gelten nur für `npm start` und `npm test`. Ein bloßes `npm run build` setzt keinen davon, sein Ergebnis startet deshalb nicht. Das `Dockerfile` setzt alle fünf Werte selbst.
- Es gibt kein nginx und damit auch keine CSP: Was sie blockiert, zeigt erst der gebaute Container.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Eigene App statt Teil der Website | Die Website kommt ohne JavaScript aus, weil das Geheimnis einer Einladung im Fragment ihrer Adresse steht ([website.md](website.md#sicherheit)). Skripte und Anmeldung unter derselben Adresse weichten diesen Schutz auf. |
| nginx-Container wie bei der Website | Verworfen: YARP bzw. `PublishAsStaticWebsite`, denn YARP in Aspire kann keine Header setzen und damit keine CSP ([website.md](website.md#entscheidungen)). |
| Auch lokal das gebaute Image statt `ng serve` im AppHost | So prüfen die Tests über den AppHost genau das Image, das Dev deployt. Mit `ng serve` fiele ein Fehler in `Dockerfile` oder `nginx.conf` erst in Dev auf. Zum Entwickeln gibt es `npm start`. |
| Build-Argumente statt Umgebungsvariablen zur Laufzeit | Aspire übergibt einem Container lokal Adressen mit dem Host `aspire.dev.internal`, die der Browser nicht erreicht. Als Build-Argument stimmt `GetPublicUrl()` lokal und in Azure. Aspire baut das Image ohnehin bei jedem Deploy und je Umgebung. In den Code kommen sie per `--define`. Verworfen: eine `config.json`, die die App beim Start lädt (ein Aufruf und ein Fehlerfall mehr vor der ersten Anzeige, und das Formular des Test-Nutzers läge auch in Dev im Bundle), `environment.ts` je Umgebung (die Werte stünden doppelt, dort und im AppHost). |
| Zustand der `Session` statt Route und Guard | Nach dem Laden ist offen, ob die Session noch gilt, denn das JWT lag nur im Speicher. Eine abgelaufene fällt zudem mitten auf einer Seite auf, ein Guard prüft aber nur beim Wechsel der Seite. So bleibt die Adresse stehen, und nach der Anmeldung erscheint die aufgerufene Seite ohne Rücksprungziel. Verworfen: Route `/anmelden` mit Guard, der das JWT im Speicher prüft (jedes Neuladen führte zur Anmeldung). |
| Zustand mit `@ngrx/signals` | Eine gemeinsame Form für Zustand, den mehrere Komponenten teilen oder der Aufrufe der API steuert, und nur die eigenen Methoden eines Stores ändern ihn. Hingenommen: rund 1 kB mehr Übertragung (Schätzung von `ng build`), und eine neue Major-Version von Angular wartet auf NgRx. Verworfen: Klassen mit Signals (gehen auch, aber jede sähe anders aus, und den Schutz vor Änderungen von außen müsste jede selbst herstellen), der klassische NgRx-Store mit Actions und Reducern (zu viel für so kleine Stores), `rxMethod` für Änderungen (der Aufrufer bekäme keinen Ausgang), `Session` als Store (ihr JWT wäre über `getState` lesbar). |
| Eigener Button für Apple | Ein `<button>` mit einem Bild aus Apples Generator für Buttons in `public/`: Apples CDN liefert es fremden Seiten nicht aus (403). Verworfen: der Button aus Apples Skript, er sieht praktisch gleich aus und bräuchte in der CSP zusätzlich `font-src data:` für seine Schrift. Bei Google gibt es die Wahl nicht, der Ablauf startet nur über den Button, den Google selbst zeichnet. |
| Google nur über den Button, ohne One Tap und ohne das Flag `use_fedcm_for_button` | Ein Ablauf für alle Browser und nur auf Klick. Verworfen: One Tap (blendet sich ungefragt ein und verlangt FedCM), das Flag (wirkt nur in Chrome, es gäbe zwei Abläufe zu prüfen). Google kann FedCM am Button auch selbst einschalten, deshalb `identity-credentials-get` nie per `Permissions-Policy` sperren. |
| CSP mit `'unsafe-inline'` für Styles und `data:` für Bilder | Der Admin-Bereich ist intern, seine CSP muss dort nicht so streng sein. `'unsafe-inline'` brauchen das CDK und die Symbole (`ng-icon`), die ihre Styles zur Laufzeit als `<style>` einfügen, und der Platzhalter, den Google bis zum fertigen Button zeichnet, `data:` braucht nur der Platzhalter. Skripte und Verbindungen bleiben streng: Sie zu lockern brächte nichts, und der Bereich bucht Credits. Verworfen: eine Nonce je Antwort per `sub_filter` (hülfe nur einem `<style>`, nicht `style`-Attributen und Bildern, und nginx verlöre für die Seite `ETag` und 304), Hashes (brächen mit jeder Änderung an Googles Skript). |
| Google auf iPhone und iPad nicht zugesichert | Google dokumentiert dort wegen des Tracking-Schutzes von Safari (ITP) nur den Redirect-Modus, das Popup ist dort ungeprüft. Betroffen sind nur Google-Konten auf diesen Geräten. Verworfen: der Redirect-Modus, er bräuchte einen öffentlichen Endpunkt, der das ID-Token per `POST` annimmt. |
| Bezeichnungen und Erklärungen der Einstellungen in der Oberfläche statt in der API | Die API liefert wie für die App nur Kennungen. Verworfen: Texte aus der API (deutsche Sätze im Backend, die nur diese eine Seite zeigt). |
| Zahlen im Textfeld mit `NumberField` statt `type="number"` | Die Seite zeigt Zahlen mit Punkt als Tausendertrennzeichen, und ein Zahlenfeld des Browsers läse „1.000“ als 1, auch bei den Beträgen der [Preise](#preise-der-ki). Unpassende Zeichen weist `NumberField` nur beim Tippen ab, in einer ganzen Zahl auch den Punkt. Eingefügtes bleibt stehen und bekommt sofort seine Meldung. Verworfen: Eingefügtes ebenso abweisen (es verschwände ohne Erklärung) oder nur seine unpassenden Zeichen entfernen (aus „1.5“ würde 15). |
| Betrag mit mehrdeutigem Punkt (`1.234`) abgelehnt statt gedeutet | Deutsch gelesen ist er 1234, englisch etwas mehr als 1, und ein falscher Preis fiele erst an den Kosten auf. Verworfen: den Punkt immer als Dezimaltrennzeichen oder immer als Tausendertrennzeichen lesen. |
| Buttons mit den eingestellten Kennungen und denen, die schon geantwortet haben, unter dem Feld für das Modell eines [Preises](#preise-der-ki) | Ist nur ein Modell eingestellt, ist das Feld von Anfang an gefüllt. Verworfen: Vorschläge per `<datalist>`, denn bei gefülltem Feld zeigen Browser nur, was zum Text passt. Verworfen auch: beide Gruppen zusammenzulegen oder eine Kennung nur in einer zu zeigen, denn ein Preis zählt nur für die Kennung, mit der der Anbieter antwortet, und die kann von der eingestellten abweichen. |
| Maskiertes Textfeld für einen [Schlüssel der KI](#schlüssel-der-ki) (`-webkit-text-security`) statt `type="password"` | Bei einem Passwortfeld bieten Browser trotz `autocomplete="off"` an, den Schlüssel zu speichern. Hingenommen: Die Eigenschaft steht in keinem Standard, Chrome, Edge, Safari und Firefox ab 114 unterstützen sie aber (Stand 2026-12-27), und ein Screenreader kann den Schlüssel bei der Eingabe im Klartext vorlesen. |
| Ein Feature `users/` mit einer Seite je Konto und Unterseiten darunter | Einstieg ist das Konto selbst (Entscheidung von Manu, 2026-12-31), und welches gemeint ist, bleibt auf jeder Unterseite sichtbar. Verworfen: ein Feature je Unterseite, denn jedes bräuchte Typ und Store des Kontos, und kein Feature importiert aus einem anderen. |
| Eine Adresse je Konto (`/user/<Konto-ID>`) und Unterseite, der Suchbegriff in keiner | Ein Konto lässt sich verlinken und übersteht das Neuladen, und Zurück führt zu den Treffern. Hingenommen: Die ID steht im Verlauf des Browsers und in jedem geteilten Link, auch wenn die Person sie selbst ins Suchfeld eingegeben hat. Sie ist eine UUID ohne Namen, und die Seite dazu sieht nur ein Konto mit [Zugang](#zugang). Verworfen: der Suchbegriff in der Adresse, etwa als Query wie beim Zeitraum des [Verbrauchs](#verbrauch-der-ki), denn er kann ein Anzeigename sein. Dafür verliert Neuladen ihn samt den Treffern. |
| Unterseiten eines Kontos nehmen seine ID aus `AccountStore`, nie aus der Route | Angular vererbt die Parameter des Pfads an geschachtelte Routen, und deren eigene gehen vor: `/user/<Konto-ID>/credits;accountId=<andere ID>` korrigierte die Credits des anderen Kontos unter dem Namen des ersten. Hingenommen: Beim Öffnen einer Unterseite laufen zwei Aufrufe nacheinander. |
| Rückfrage bei offener [Korrektur](#credits-korrigieren) per `canDeactivate`, dazu `canceledNavigationResolution: "computed"` in `app.config.ts` | Der Guard sieht jeden Weg innerhalb des Bereichs: Links, Seitenleiste und „Zurück“ im Browser. Mit der Vorgabe von Angular (`"replace"`) überschriebe der Router nach „Abbrechen“ den Eintrag im Verlauf, zu dem die Person zurückwollte, und das nächste „Zurück“ führte eine Seite zu weit. Jedes weitere „Zurück“ ist für den Router eine neue Navigation: Der Dialog bleibt dabei offen (`closeOnNavigation`), seine Antwort gilt für das letzte Ziel, und ein Schritt vorwärts auf dieselbe Seite schließt ihn. Hingenommen: Wer nach „Zurück“ bleibt, steht danach oben auf der Seite, denn der Router stellt den Verlauf mit einem Schritt vorwärts wieder her und scrollt dabei wie bei einer neuen Seite. Verworfen: während einer Korrektur Links zu sperren (Seitenleiste und „Zurück“ blieben offen, und bei unklarem Ausgang säße die Person fest). |
| Dieselbe Vorgangs-ID einer Korrektur nur nach unklarem Ausgang und nur für dieselbe Menge und Begründung | Die API erkennt eine Wiederholung allein an der ID: Unter einer schon gebuchten bliebe eine geänderte Korrektur ohne Wirkung und sähe wie ein Erfolg aus. Verworfen: die ID je Aufruf neu (nach einer verlorenen Antwort buchte der zweite Versuch doppelt) oder eine je geöffnetem Konto. |
| Diagramm als eigenes SVG (`DayChart`) statt einer Bibliothek | Balken je Tag brauchen wenig Code und keine Abhängigkeit. Verworfen (Stand 2026-12-26): Chart.js 4.6.4 (wiegt unkomprimiert rund 226 kB, und sein `<canvas>` braucht die Tabelle trotzdem), ECharts 6.1.0 (wiegt unkomprimiert schon in der kleinsten fertigen Fassung rund 500 kB), uPlot (seit März 2025 ohne neue Version). |
| Ein Regler unter dem Diagramm statt Balken mit eigenem Fokus | Für die Tastatur ist es ein Halt statt bis zu 366, und die Bedienung bringt der Browser mit. |
| Dialog aus `@angular/cdk` statt nativem `<dialog>` | Eine gemeinsame Grundlage für jedes Overlay, und die Seite dahinter scrollt nicht mit. Hingenommen: rund 13 kB mehr Übertragung (Schätzung von `ng build`) und Styles, die das CDK zur Laufzeit als `<style>` einfügt ([CSP](#sicherheit)). Die Seite dahinter versteckt das CDK nur vor Screenreadern (`aria-hidden`), `ConfirmDialog` macht sie deshalb selbst `inert`. Weitere Vorgaben des CDK passen nicht, die Gründe stehen in `ConfirmDialog`. |
| Kein Inlining von kritischem CSS (`inlineCritical: false`) | Angular schreibt sonst auch ein Inline-Skript in die `index.html`, das erst das ganze Stylesheet einschaltet. Die CSP blockiert es, und die Seite erscheint nur mit den kritischen Styles. |
| Keine Styles an Komponenten, nur Tailwind | So steht das Aussehen nur in Tailwind-Klassen: im Template, in `src/styles.css` und in den Kopien unter `src/helm`. Das Budget von 0 B für Styles von Komponenten prüft es bei jedem Build. |
| Bausteine und Aussehen von [Spartan](https://spartan.ng) | Das Gegenstück zu shadcn/ui für Angular (MIT) baut auf Tailwind 4 und dem CDK auf, die der Admin-Bereich ohnehin nutzt. Die Bausteine liegen als Kopien in `src/helm`, gewöhnliche Abhängigkeiten sind `@spartan-ng/brain` und die kleinen Pakete, die die Kopien brauchen (Symbole von `@ng-icons`, `class-variance-authority`, `cn`, `tw-animate-css`). Verworfen: Angular Material (sieht nach Google aus und bringt neben Tailwind eine eigene Gestaltung mit), PrimeNG (die aktuelle Version braucht einen Lizenzschlüssel, Stand 2026-12-26), eine fertige Vorlage für Admin-Bereiche (gibt Layout und Struktur vor). Hingenommen: Eine neue Major-Version von Angular wartet auch auf Spartan, `@spartan-ng/brain` hat auf npm nur einen Maintainer, und der erste Aufruf überträgt rund 190 statt 139 kB (Schätzung von `ng build`). |
| Nur hell, neutrale Basis mit dem Orange von Murmli | Entscheidung von Manu (2026-12-26): Der Admin-Bereich soll wie ein moderner Admin-Bereich aussehen und trotzdem nach Murmli. Eine dunkle Fassung gibt es bewusst nicht. |
| Nur Biome, kein ESLint | Ein Linter wie in `src/auth` und `src/website`, die Templates prüft der Compiler von Angular beim Build streng. `angular-eslint` brächte rund 100 weitere Pakete. Biome unterstützt Angular noch nicht offiziell ([biomejs/biome#9513](https://github.com/biomejs/biome/issues/9513)): Es prüft nur Templates in `.html`-Dateien, scheitert an `<` in Ausdrücken, und sein Formatter für HTML bleibt aus, weil er `@switch` und `@let` zerstört. Die Regel `useValidAnchor` ist aus, weil sie `routerLink` nicht kennt und jeden solchen Link ohne `href` meldet. |
| Eigener Ordner je Komponente auch bei gleichem Namen (`settings/settings/settings.ts`), geprüft per Biome-Plugin (`component-folder.grit`) | Die Regel gilt so ohne Ausnahme für jedes Feature mit mehr als einer Komponente, und `ng generate component` legt die Ordner genauso an. Verworfen: die Seite direkt im Ordner des Features (läge wieder neben Stores und Typen) und eigene Namen wie `settings-page/` (andere Klassen und Selektoren ohne Nutzen). Das Plugin läuft in `npm run check` mit und braucht keine weitere Abhängigkeit. Es vergleicht nur Ordner und Namen einer einzelnen Datei und kann `settings/settings.ts` deshalb nicht von einem Feature unterscheiden, das nur aus einer Komponente besteht, etwa `start/start.ts`. |
| TypeScript 6 statt 7 | `@angular/build` und `@angular/compiler-cli` 22.3 akzeptieren nur TypeScript 6.0 (`src/auth` nutzt 7). |
| `noindex` als Header statt Meta-Tag oder `robots.txt` | Der Header gilt für jede Antwort, nicht nur für HTML. Eine `robots.txt` mit Verbot hielte Suchmaschinen davon ab, das `noindex` zu lesen. |
| Kein `WithTelemetry` für `admin` | nginx hat kein OpenTelemetry, Access-Logs sind aus. |
| 0 Replikate im Leerlauf | Kosten. Den Kaltstart merken nur die wenigen, die den Admin-Bereich nutzen. |
