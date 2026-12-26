# Admin-Bereich

Pfade gelten ab dem Wurzelordner des Repos, wo nichts anderes steht. Die allgemeinen Regeln stehen in der [AGENTS.md](../../AGENTS.md) dort.

## Lokale Checks

Dieselben Checks wie in der CI:

- Admin-Bereich (`src/admin`): `npm ci`, `npm run check`, `npm test`, `npm run build`.

## Regeln

Hintergrund und Entscheidungen: [docs/admin.md](../../docs/admin.md)

- Der Admin-Bereich (`src/admin`) ist eine statische Angular-App und läuft nur über nginx aus `src/admin/Dockerfile` (`nginx.conf` als `conf.d/default.conf`), nie über YARP, `PublishAsStaticWebsite` oder einen Node-Server. Alles Dynamische läuft im Browser gegen API und `auth`.
- Er ist eine eigene App und nie Teil der Website, auch nicht unter deren Adresse.
- Die CSP in `nginx.conf` nie lockern: kein `'unsafe-inline'`, kein `'unsafe-eval'`, kein `data:`, keine Nonce, kein Wildcard. Einzige Ausnahme sind die fünf Quellen, die Apple und Google für die Anmeldung brauchen ([docs/admin.md](../../docs/admin.md#quellen-von-apple-und-google)): nie eine weitere, nie eine kürzere Adresse. `connect-src` nennt daneben nur die Build-Argumente `API_ORIGIN` und `AUTH_ORIGIN`, nie feste Adressen. Sie setzt nur `AddAdmin` (`src/backend/Murmli.Backend.Aspire/Admin/Extensions.cs`) aus `GetPublicUrl()` von `api` und `auth`.
- `Referrer-Policy` nie auf `no-referrer` und `Cross-Origin-Opener-Policy` nie auf `same-origin`: Das erste bricht den Button von Google, das zweite die Popups beider Anbieter ([docs/admin.md](../../docs/admin.md#sicherheit)).
- Keine Styles an Komponenten (`styles`, `styleUrl`, `styleUrls`), nur Tailwind-Klassen und `src/admin/src/styles.css`: Angular fügt sie zur Laufzeit als `<style>` ein, die CSP blockiert sie, und die Komponente erscheint ohne Fehlermeldung beim Bauen ungestylt. Deshalb steht das Budget `anyComponentStyle` in `angular.json` auf 0 B und lässt `npm run build` scheitern, nie anheben.
- Kein `[formField]` an einem `<input>` vom Typ `date`, `datetime-local`, `month`, `time` oder `week` ohne `DateField` (Attribut `appDateField`, `src/admin/src/app/shared/date-field.ts`): Signal Forms fügt sonst ein `<style>` ein, das die CSP blockiert.
- Kein `style`-Attribut und kein `[attr.style]` in Templates, die CSP blockiert beide. `[attr.style]` meldet kein Check. Erlaubt sind Bindungen wie `[style.width.px]`.
- In `angular.json` bleibt `inlineCritical` auf `false` und `security.autoCsp` aus: Beide schreiben Inline-Skripte oder -Styles in die `index.html`. Auch `subresourceIntegrity` bleibt aus: Sobald es nachgeladene Chunks gibt, schreibt es eine Import-Map als Inline-Skript.
- Nichts von fremden Servern (Schriften, Bilder, Skripte, Analytics), kein Tracking, keine Access-Logs. Einzige Ausnahme sind die Skripte von Apple und Google und was sie für die Anmeldung nachladen. Nur `IdentityProviders` lädt sie, und nur, wenn die Anmeldeseite erscheint, nie in `index.html` oder beim Start der App.
- Das JWT nur im Speicher von `Session` (`src/admin/src/app/session/session.ts`) halten, ID-Tokens von Apple und Google nur bis zum Aufruf von `auth`: nie in `localStorage`, `sessionStorage`, IndexedDB, ein Cookie, eine Adresse oder ein Log. Die Session steht nur im `HttpOnly`-Cookie von `auth`, kein Skript bekommt sie zu sehen.
- Ob jemand angemeldet ist, entscheidet nur der Zustand von `Session`, nie eine Route oder ein Guard ([docs/admin.md](../../docs/admin.md#anmeldung-und-session)). Kein `resolve` an Routen: Es läuft schon vor der Anmeldung und danach nicht noch einmal, Daten stattdessen in der Komponente laden.
- Ob das Konto Zugang hat, entscheidet nur der Zustand von `AdminAccess`. Auf fehlenden Zugang reagiert nur `adminAccessInterceptor`, nie eine Seite selbst, und nur auf den Problem-Typ `admin-access-missing`, nie auf ein bloßes 403 ([docs/admin.md](../../docs/admin.md#zugang)).
- Die API nur über `HttpClient` (auch `httpResource`) mit `apiOrigin` aus `CONFIGURATION` aufrufen, nie per `fetch`: Den Header `Authorization`, das Erneuern und die eine Wiederholung nach 401 übernimmt `accessTokenInterceptor`, nie der Aufrufer. Mit `auth` sprechen nur `Session` und `SignInAttempt`.
- Werte aus dem Build liest der Code nur über `CONFIGURATION` (`src/admin/src/app/configuration.ts`), einzige Ausnahme ist `TEST_USER_SIGN_IN` in `sign-in.ts`. Ein neuer Wert gehört außer dorthin in `define` der Konfiguration `development` in `angular.json` (für `npm start` und `npm test`), ins `Dockerfile` und in `AddAdmin`. Alle stehen im ausgelieferten JavaScript, also nie ein Geheimnis ([docs/admin.md](../../docs/admin.md#auslieferung-und-werte)).
- `TEST_USER_SIGN_IN` übergibt `AddAdmin` nur im Run-Mode, nie im Publish-Mode, und immer als `"true"` in Kleinbuchstaben: Der Wert wird zu JavaScript.
- Nur Deutsch, Texte direkt in den Templates. Ausgenommen sind in `src/admin/src/app/settings` die Bezeichnungen und Erklärungen der Einstellungen (`setting-text.ts`) und die Wörter, die zur Darstellung eines Werts gehören (`setting-value.ts`, „kein Eintrag“ in `setting-item.ts`), in `src/admin/src/app/ai-usage` die Namen der Aktionen (`ai-action-text.ts`) und die Wörter zur Darstellung der Kosten (`ai-cost.ts`), in `src/admin/src/app/ai-model-prices` die Wörter zur Darstellung eines Preises und seiner Änderungen (`ai-model-price-value.ts`).
- Bezeichnungen und Erklärungen der Einstellungen (`src/admin/src/app/settings/setting-text.ts`) sagen nur, was [docs/billing.md](../../docs/billing.md#einstellungen) sagt, nie Regeln, Gründe oder Mengen aus dem BackOffice: Repo und Bundle sind öffentlich.
- Echte Werte der Einstellungen, echte Produkt-Ids, der echte Verbrauch der KI, ihre echten Preise und Kosten, das echte Modell und echte Konten (Konto-ID, Anzeigename, Kontostand, Begründung einer Korrektur) nie in Code, Tests, Doku oder Screenshots, auch nicht als Platzhalter oder Beispiel, nur erfundene.
- Werte und Preise ändert und Credits korrigiert im Admin-Bereich nur ein Mensch: Agents benutzen ihn nur lokal und in Tests, nie in Dev oder einer anderen Umgebung ([docs/billing.md](../../docs/billing.md#einen-wert-ändern), [Korrekturen](../../docs/billing.md#korrekturen), [docs/ai.md](../../docs/ai.md#preise-und-kosten)).
- Konto-IDs anderer, Anzeigenamen, Suchbegriffe und Begründungen nie in der Adresse einer Seite, der URL eines Aufrufs, einem Speicher des Browsers oder einem Log, nur im Speicher der Seite und im Body ([docs/admin.md](../../docs/admin.md#credits-korrigieren)).
- Eine Korrektur von Credits geht nur nach unklarem Ausgang und nur mit unveränderter Menge und Begründung unter derselben Vorgangs-ID noch einmal hinaus, sonst immer unter einer neuen ([docs/admin.md](../../docs/admin.md#entscheidungen)).
- Jede Seite, die etwas ändert, lässt es mit `ConfirmDialog` bestätigen und zeigt die bisherigen Änderungen mit `ChangeHistory` (beide in `src/admin/src/app/shared`), nie mit einer eigenen Fassung ([docs/admin.md](../../docs/admin.md#aufbau)).
- Einen Verlauf je Tag zeigt nur `DayChart` (`src/admin/src/app/shared`), nie eine Bibliothek für Diagramme ([docs/admin.md](../../docs/admin.md#entscheidungen)).
- Welcher Tag heute ist, sagt nur die API, nie die Uhr des Geräts: Tage zählen nach deutscher Zeit, gleich in welcher Zeitzone der Browser läuft. Die Grenzen des Zeitraums in `src/admin/src/app/ai-usage` (`period.ts` und die Meldung in `ai-usage.html`) nur gemeinsam mit denen in `AiUsageEndpoints` ändern ([docs/admin.md](../../docs/admin.md#verbrauch-der-ki)).
- Templates nur in `.html`-Dateien (`templateUrl`): Inline-Templates prüft Biome nicht. Kein Vergleich mit `<` in einem Ausdruck im Template (etwa `@if (count() < 3)`), Biome kann ihn nicht parsen, stattdessen `computed`.
- Nichts nachladen: Routen direkt (`component`), nie per `loadComponent` oder `loadChildren`, kein `@defer` und kein dynamisches `import()`. Nach einem Deploy bekommt ein offener Tab für alte Chunks 404.
- Templates in eigenen Dateien und direkt geladene Routen weichen bewusst von den Best Practices des MCP-Servers `angular-cli` ab.
- Die Node-Version in `src/admin/.nvmrc` und im Basis-Image des `Dockerfile` gleich halten, beide nur als Major.
- Die Angular-Pakete nur gemeinsam aktualisieren, TypeScript nur innerhalb dessen, was `@angular/build` akzeptiert.
- Spec-Dateien teilen sich ein `document` (`ng test` läuft ohne Isolation), und welche davor lief, wechselt: Was ein Test dort leer braucht, räumt er vorher selbst auf, nicht erst danach.
- Jede Änderung an `src/admin` einmal im gebauten Container aus `aspire run` mit headless Chromium prüfen, immer samt Anmelden mit dem Test-Nutzer, Neuladen und Abmelden, und die Konsole auf CSP-Meldungen durchsehen ([docs/admin.md](../../docs/admin.md#lokal-prüfen)): Die Tests über den AppHost sehen nur die Header. Erlaubt sind nur die [erwarteten Meldungen](../../docs/admin.md#meldungen-in-der-konsole), die von Googles Platzhalter sind kein Grund, die CSP zu erweitern.
