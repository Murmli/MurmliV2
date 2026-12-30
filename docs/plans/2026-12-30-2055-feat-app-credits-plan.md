---
title: Credits in der App anzeigen - Plan
type: feat
date: 2026-12-30
topic: app-credits
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-brainstorm
execution: code
---

# Credits in der App anzeigen - Plan

## Goal Capsule

- **Objective:** Wer Einträge der Einkaufsliste von der KI bereinigen lässt, sieht, wie viele Credits noch da sind, wohin sie gegangen sind und warum ein Eintrag unbereinigt bleibt.
- **Product authority:** Issue #280 im Milestone „Abo 1: Credits verbrauchen“. Wo dieser Plan davon abweicht, gilt der Plan, siehe Key Decisions. Rohe Einträge (#279) sind nicht Teil dieses Plans.
- **Open blockers:** Keine für die Planung. Für die Umsetzung siehe Dependencies / Assumptions.

---

## Product Contract

### Summary

Rechts in der Statuszeile der Einkaufsliste stehen ein Blitz und der Kontostand als Zahl. Ein Tipp darauf öffnet eine Credits-Seite mit Kontostand, Preisen und Verlauf, die auch über eine Zeile in den Einstellungen erreichbar ist. Der Blitz kennzeichnet künftig jede KI-Funktion, die Credits kostet.

### Problem Frame

Das Bereinigen von Einträgen der Einkaufsliste ist die erste Funktion, die Credits kostet. Das Backend führt den Kontostand und bucht ab, die App zeigt davon nichts. Man merkt deshalb nicht, dass die Credits zur Neige gehen.

Fehlt die Deckung, bleibt ein Eintrag roh und behält die Markierung „noch nicht von der KI bearbeitet“. Einen Grund nennt der Eintrag nach #279 bewusst nicht. Ohne Anzeige der Credits sieht das wie ein Fehler der App aus.

### Key Decisions

- **Blitz und Kontostand stehen in der Statuszeile der Einkaufsliste** (session-settled: user-directed — chosen over eine Anzeige nur in den Einstellungen, ein Symbol im Eingabefeld und eine Anzeige im Kopf jedes Tabs: Der Stand soll dort im Blick bleiben, wo Credits verbraucht werden). Governs R1, R2, R3.
- **Der Blitz ist das Zeichen für KI-Funktionen, die Credits kosten** (session-settled: user-approved — chosen over den Funken: Der Funke steht schon für den Chat-Tab und den Assistenten im Onboarding). Governs R1, R19, R20.
- **Ein Tipp auf den Blitz führt zum Grund** (session-settled: user-approved — chosen over reine Kennzeichnung und einen eigenen Hinweis an der Liste: Er schließt die Lücke ohne dritte Markierung am Eintrag). Governs R2, R8.
- **Offline bleibt der letzte Stand sichtbar** (session-settled: user-directed — chosen over einen Hinweis anstelle der Zahl: Ein alter Stand hilft mehr als keiner, solange er als alt erkennbar ist). Weicht von #280 ab, das den Stand nur im Speicher hält. Governs R11, R12, R13, R14.
- **Die Abo-Angaben werden gleich mitgebaut** (session-settled: user-approved — chosen over ein Verschieben nach Abo 2: Das Backend liefert sie schon, und kein anderes Issue würde die Anzeige bauen). Governs R7.
- **Der Kontostand ist eine Zahl, kein Balken.** Ein Balken braucht einen Höchstwert, den es ohne Abo-Periode nicht gibt. Governs R1, R5.
- **Preise stehen gesammelt auf der Credits-Seite, nicht an einzelnen Knöpfen.** Das Bereinigen hat keinen eigenen Knopf. Governs R6.

### Requirements

**Statuszeile und Einstellungen**

- R1. Die Statuszeile einer geöffneten Einkaufsliste zeigt rechts den Blitz und daneben den Kontostand als Zahl, auch wenn er 0 oder kleiner ist.
- R2. Ein Tipp auf Blitz oder Zahl öffnet die Credits-Seite, ein Tipp auf den übrigen Teil der Zeile weiterhin die Einzelheiten zum Abgleich. Beide Ziele sind auch für Screenreader getrennt und benannt.
- R3. Wird die Zeile zu schmal, kürzt die App den Text zu Abgleich und Fortschritt, nie die Zahl der Credits.
- R4. Die Einstellungen enthalten eine Zeile „Credits“ mit dem Kontostand, die dieselbe Credits-Seite öffnet.

**Credits-Seite**

- R5. Die Seite zeigt den Kontostand als Zahl und unterscheidet den eigenen von dem des Zahlers einer Abo-Teilung, die in der App „Familie“ heißt.
- R6. Die Seite nennt den Preis jeder Aktionsart, immer aus der Antwort des Backends und nie aus Werten in der App.
- R7. Die Seite zeigt Kontingent, Ende der laufenden Periode und den Verfall von Credits, soweit das Backend sie liefert. Fehlen sie, lässt die Seite sie weg, ohne daraus „kein Abo“ zu schließen.
- R8. Fehlt nach dem Kontostand die Deckung, erklärt die Seite, dass Einträge deshalb unbereinigt bleiben. Sie verspricht nicht, dass alle nachgeholt werden.
- R9. Die Seite zeigt den Verlauf der Buchungen, neueste zuerst, mit Zeitpunkt, Menge samt Richtung und Funktion oder Art, und lädt ältere Buchungen nach.
- R10. Aktionsart, Herkunft, Art und Anlass benennt die App mit eigenen Texten in Deutsch und Englisch, eine unbekannte Kennung mit einem allgemeinen Text. Aus dem Verlauf rechnet sie nie einen Kontostand.

**Aktualität und Nutzung ohne Netz**

- R11. Ohne Netz und bei einer Störung des Servers zeigt die App den zuletzt geladenen Stand aus Kontostand, Preisen und Abo-Angaben, auch nach einem Neustart der App.
- R12. Kann die App den Stand nicht aktualisieren, stellt sie die Zahl in Statuszeile und Einstellungen abgeschwächt dar. Die Credits-Seite nennt den Zeitpunkt des letzten Abrufs und weist darauf hin, dass der Stand veraltet sein kann.
- R13. Hat die App noch keinen Stand geladen, zeigt die Statuszeile nur den Blitz und die Einstellungen die Zeile ohne Zahl. Die Credits-Seite erklärt, dass man dafür Netz braucht oder der Server gerade nicht antwortet.
- R14. Der Verlauf braucht Netz. Ohne Netz und bei einer Störung des Servers steht an seiner Stelle ein Hinweis.
- R15. Fehlendes Netz und eine Störung des Servers lösen bei Kontostand und Verlauf nie den allgemeinen Fehlerdialog aus.
- R16. Die App ruft den Stand neu ab beim Öffnen der Einkaufsliste, der Einstellungen und der Credits-Seite, bei der Rückkehr in die App, beim Herunterziehen der Credits-Seite und wenn der Abgleich einen bereinigten Eintrag bringt.

**Datenschutz**

- R17. Beim Abmelden und beim Löschen des Kontos entfernt die App den gespeicherten Stand und den Verlauf. Ein danach angemeldetes Konto sieht sie nie.
- R18. Kontostand, Preise und Verbrauch stehen in keinem Log der App und gehen nie an Sentry.

**Kennzeichnung und Texte**

- R19. Jede KI-Funktion, die Credits kostet, trägt den Blitz, und die Repo-Doku verlangt das für jede weitere.
- R20. Der Blitz steht in der App für nichts anderes und sieht unabhängig vom Kontostand gleich aus.
- R21. Kein Text der App nennt „Tokens“ oder eine Menge Startguthaben, weder in Deutsch noch in Englisch. Der Hinweis auf das Startguthaben im Onboarding bleibt ohne Zahl.
- R22. Texte, die Regeln zu Credits erklären, folgen [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23).

### Key Flows

- F1. Stand im Blick behalten
  - **Trigger:** Jemand öffnet die Einkaufsliste.
  - **Steps:** Die Statuszeile zeigt den letzten Stand und ruft den neuen ab. Die Person gibt etwas ein, der Eintrag wird im Backend bereinigt, das Ergebnis kommt über den Abgleich an, und die Zahl ändert sich.
  - **Covered by:** R1, R16
- F2. Herausfinden, warum ein Eintrag wartet
  - **Trigger:** Ein Eintrag bleibt „noch nicht von der KI bearbeitet“.
  - **Steps:** Die Person sieht den Kontostand in der Statuszeile, tippt darauf und liest auf der Credits-Seite den Grund.
  - **Covered by:** R2, R8
- F3. Ohne Netz nachsehen
  - **Trigger:** Jemand öffnet die Credits-Seite ohne Netz.
  - **Steps:** Die Seite zeigt den letzten Stand mit Zeitpunkt und Hinweis, an der Stelle des Verlaufs steht der Hinweis auf fehlendes Netz.
  - **Covered by:** R11, R12, R14

### Acceptance Examples

- AE1. **Covers R11, R12.** Given die App hat gestern einen Stand geladen, when sie heute ohne Netz neu startet, then zeigt die Statuszeile die Zahl von gestern abgeschwächt, und die Credits-Seite nennt den Zeitpunkt samt Hinweis.
- AE2. **Covers R13.** Given ein frisch angemeldetes Konto ohne geladenen Stand, when kein Netz da ist, then steht in der Statuszeile der Blitz ohne Zahl.
- AE3. **Covers R17.** Given Konto A hat einen gespeicherten Stand, when A sich abmeldet, Konto B sich anmeldet und das Netz vor dem ersten Abruf wegfällt, then sieht B keine Zahl von A.
- AE4. **Covers R9, R10.** Given der Verlauf enthält einen Verfall, der den Kontostand hebt, und eine unbekannte Kennung, when die Seite ihn zeigt, then steht der Verfall mit positiver Richtung da und die unbekannte Buchung mit einem allgemeinen Text.
- AE5. **Covers R6.** Given ein Preis ändert sich im Backend, when die App den Stand neu abruft, then zeigt sie den neuen Preis ohne Update.
- AE6. **Covers R7.** Given das Backend liefert keine Periode, when die Credits-Seite öffnet, then fehlen die Angaben dazu, und nirgends steht „kein Abo“.
- AE7. **Covers R2, R3.** Given eine schmale Anzeige mit großer Schrift und langem Text zum Abgleich, when die Statuszeile erscheint, then ist der Text gekürzt, die Zahl vollständig, und beide Ziele lassen sich einzeln antippen.

### Scope Boundaries

- Ein Platz für den Kontostand außerhalb von Einkaufsliste, Einstellungen und Credits-Seite, etwa im Kopf jedes Tabs (#462).
- Eine Warnung, wenn die Credits knapp werden.
- Eine laufende Aktualisierung bei jeder Buchung über die Auslöser in R16 hinaus.
- Kauf und Paywall (#284). Bis dahin bietet die Credits-Seite bei fehlender Deckung keinen Ausweg an.
- Texte und Weg für ein gesperrtes Konto (#134) und der Verbrauch je Mitglied einer Abo-Teilung (#288).
- Rohe Einträge und ihre zwei Markierungen (#279). Am einzelnen Eintrag kommt nichts hinzu.

### Dependencies / Assumptions

- #279 wird zuerst umgesetzt. Kontostand, Preise und Verlauf hängen nicht daran, die Prüfung einer echten Abbuchung und der Abruf nach einem bereinigten Eintrag schon.
- Die Endpunkte für Kontostand, Preise und Verlauf aus #278 sind ausgeliefert.
- Für die Texte nach R22 braucht die umsetzende Person Lesezugriff auf das BackOffice.

### Outstanding Questions

**Deferred to Planning**

- Wie die App den Stand auf dem Gerät speichert, sodass R17 ohne eigene Sonderfälle gilt.
- Woran die App erkennt, dass ein ankommender Eintrag gerade bereinigt wurde (R16), und wie sie mehrere Abrufe kurz hintereinander zusammenfasst.
- Welche Beschreibung der Statuszeile in der Repo-Doku sich ändert, weil sie heute ein einziges Tippziel ist.

### Sources / Research

- `docs/api.md`: Vertrag der Endpunkte für Kontostand, Preise und Verlauf, samt unbekannten Kennungen, fehlender Periode und Seiten des Verlaufs.
- `docs/billing.md` und `docs/ai.md`: Buchungen, fehlende Deckung und Nachholen.
- `docs/app.md`: Statuszeile der Einkaufsliste, Requests ohne Fehlerdialog, Netzstatus.
- `src/app/lib/app/features/shopping_list/views/sync_status/sync_status_line.dart`: heutige Statuszeile, die als Ganzes ein Tippziel ist.
- `src/app/lib/app/features/settings/widgets/account/account_card.dart`: Muster für eine Zeile, die eine Unterseite öffnet.
- `src/app/lib/app/core/api/requests/send_api_request.dart`: Requests, deren Fehler der Aufrufer selbst zeigt.
- `src/app/lib/app/features/settings/providers/account_actions_provider.dart`: was beim Löschen des Kontos vom Gerät verschwindet.
- #462: Skizze der Varianten für den Ort des Kontostands.
