# Admin-Bereich

Pfade gelten ab dem Wurzelordner des Repos, wo nichts anderes steht. Die allgemeinen Regeln stehen in der [AGENTS.md](../../AGENTS.md) dort.

## Lokale Checks

Dieselben Checks wie in der CI:

- Admin-Bereich (`src/admin`): `npm ci`, `npm run check`, `npm test`, `npm run build`.

## Regeln

Hintergrund und Entscheidungen: [docs/admin.md](../../docs/admin.md)

- Der Admin-Bereich (`src/admin`) ist eine statische Angular-App und läuft nur über nginx aus `src/admin/Dockerfile` (`nginx.conf` als `conf.d/default.conf`), nie über YARP, `PublishAsStaticWebsite` oder einen Node-Server. Alles Dynamische läuft im Browser gegen die API.
- Er ist eine eigene App und nie Teil der Website, auch nicht unter deren Adresse.
- Die CSP in `nginx.conf` nie lockern: kein `'unsafe-inline'`, kein `'unsafe-eval'`, keine Nonce, kein Wildcard. `connect-src` nennt nur die Build-Argumente `API_ORIGIN` und `AUTH_ORIGIN`, nie feste Adressen. Sie setzt nur `AddAdmin` (`src/backend/Murmli.Backend.Aspire/Admin/Extensions.cs`) aus `GetPublicUrl()` von `api` und `auth`.
- Keine Styles an Komponenten (`styles`, `styleUrl`, `styleUrls`), nur Tailwind-Klassen und `src/admin/src/styles.css`: Angular fügt sie zur Laufzeit als `<style>` ein, die CSP blockiert sie, und die Komponente erscheint ohne Fehlermeldung beim Bauen ungestylt. Deshalb steht das Budget `anyComponentStyle` in `angular.json` auf 0 B und lässt `npm run build` scheitern, nie anheben.
- Kein `style`-Attribut und kein `[attr.style]` in Templates, die CSP blockiert beide. `[attr.style]` meldet kein Check. Erlaubt sind Bindungen wie `[style.width.px]`.
- In `angular.json` bleibt `inlineCritical` auf `false` und `security.autoCsp` aus: Beide schreiben Inline-Skripte oder -Styles in die `index.html`. Auch `subresourceIntegrity` bleibt aus: Sobald es nachgeladene Chunks gibt, schreibt es eine Import-Map als Inline-Skript.
- Nichts von fremden Servern (Schriften, Bilder, Skripte, Analytics), kein Tracking, keine Access-Logs.
- Nur Deutsch, Texte direkt in den Templates.
- Templates nur in `.html`-Dateien (`templateUrl`): Inline-Templates prüft Biome nicht. Kein Vergleich mit `<` in einem Ausdruck im Template (etwa `@if (count() < 3)`), Biome kann ihn nicht parsen, stattdessen `computed`.
- Nichts nachladen: Routen direkt (`component`), nie per `loadComponent` oder `loadChildren`, kein `@defer` und kein dynamisches `import()`. Nach einem Deploy bekommt ein offener Tab für alte Chunks 404.
- Templates in eigenen Dateien und direkt geladene Routen weichen bewusst von den Best Practices des MCP-Servers `angular-cli` ab.
- Die Node-Version in `src/admin/.nvmrc` und im Basis-Image des `Dockerfile` gleich halten, beide nur als Major.
- Die Angular-Pakete nur gemeinsam aktualisieren, TypeScript nur innerhalb dessen, was `@angular/build` akzeptiert.
- Jede Änderung an `src/admin` einmal im gebauten Container mit headless Chromium öffnen und die Konsole auf CSP-Meldungen prüfen ([docs/admin.md](../../docs/admin.md#lokal-prüfen)): Die Tests über den AppHost sehen nur die Header.
