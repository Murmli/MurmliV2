# Admin-Bereich

Eigene Web-App für die Verwaltung von Murmli, in Dev die Container App `admin`. Freigeschaltete Konten sollen hier Einstellungen ändern und Auswertungen ansehen, beides geht bisher nur per SQL in der Datenbank der Umgebung. Derzeit gibt es nur das Gerüst mit einer Startseite, ohne Anmeldung und ohne Inhalte, und die App ruft noch keinen Dienst auf. Entschieden, aber noch nicht gebaut: die Anmeldung mit Apple und Google ([#323](https://github.com/Murmli/MurmliV2/issues/323)), der Zugang nur für freigeschaltete Konten ([#324](https://github.com/Murmli/MurmliV2/issues/324)), die Einstellungen ([#325](https://github.com/Murmli/MurmliV2/issues/325)) und die Auswertung der KI ([#326](https://github.com/Murmli/MurmliV2/issues/326)). Jeder Punkt entfällt hier mit seiner Umsetzung.

## Aufbau

- Angular 22 mit Tailwind 4 in `src/admin`, statisch gebaut und ausgeliefert von nginx aus `src/admin/Dockerfile`. `nginx.conf` ersetzt dort `conf.d/default.conf`, die `nginx.conf` des Images bleibt. Alles Dynamische läuft im Browser.
- Die Routen stehen in `src/app/app.routes.ts`: die Startseite (`start/`) und für jeden unbekannten Pfad „Seite nicht gefunden“ (`not-found/`).
- Die Oberfläche gibt es nur auf Deutsch, die Texte stehen direkt in den Templates.
- Die Farben stehen als Theme von Tailwind in `src/styles.css`, hell und dunkel nach der Einstellung des Systems.

## Adressen

| Umgebung | Adresse |
| --- | --- |
| lokal (`aspire run`) | `http://localhost:5022`, fest |
| Dev | Standard-Domain der Container App `admin` |

Entschieden, aber noch nicht gebaut: In Dev bekommt der Admin-Bereich die Custom Domain `admin.dev.murmli.de` ([#322](https://github.com/Murmli/MurmliV2/issues/322)). Dieser Hinweis entfällt, sobald der AppHost sie an `admin` hängt ([azure.md](azure.md#custom-domain)).

## Sicherheit

- nginx setzt an jeder Antwort, auch an 404, die CSP `default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src <API_ORIGIN> <AUTH_ORIGIN>; base-uri 'self'; form-action 'none'; frame-ancestors 'none'`. Sie erlaubt nur eigene Skripte und Styles, nur Verbindungen zu API und Anmeldedienst der Umgebung und kein Einbetten in andere Seiten. `base-uri` ist `'self'` statt `'none'`, weil Angular `<base href="/">` braucht.
- Ein Verstoß gegen die CSP bricht keinen Build, der Browser blockiert ihn erst beim Anzeigen. Vorher fallen nur zwei Fälle auf: Styles an Komponenten am Budget von 0 B beim Build und ein `style`-Attribut an der Regel `noInlineStyles` von Biome.
- Dazu kommen `Referrer-Policy: no-referrer`, `X-Content-Type-Options: nosniff` und `X-Robots-Tag: noindex`. Mit `add_header_inherit merge` (ab nginx 1.29.3) behalten Locations mit eigenen Headern diese.
- Nichts von fremden Servern: keine Schriften, Bilder, Skripte oder Analytics, kein Tracking.
- Keine Access-Logs (`access_log off`), deshalb keine IP-Adressen in den Logs.

## Auslieferung und Werte

`AddAdmin` in `Admin/Extensions.cs` des AppHost baut das Image aus `src/admin/Dockerfile` mit den Build-Argumenten `API_ORIGIN` und `AUTH_ORIGIN` aus `GetPublicUrl()` von `api` und `auth`: lokal `http://localhost:5020` und `http://localhost:5021`, in Dev `https://api.dev.murmli.de` und `https://id.dev.murmli.de`. Sie stehen nur in `connect-src`, `envsubst` setzt sie beim Bau des Images in die `nginx.conf` ein. Fehlt eines, bricht der Bau ab. In Azure läuft der Admin-Bereich als Container App mit 0 bis 1 Replikaten, 0,25 CPU und 0,5 Gi Speicher, den Health-Check auf `/` gibt es nur lokal. `aspire run` und `dotnet test` bauen das Image lokal.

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

Container bauen und unter `http://localhost:8080` starten:

```bash
docker build -t murmli-admin --build-arg API_ORIGIN=http://localhost:5020 --build-arg AUTH_ORIGIN=http://localhost:5021 .
docker run --rm -p 8080:8080 murmli-admin
```

Die geänderten Seiten dort einmal in headless Chromium öffnen und die Konsole auf CSP-Meldungen prüfen. Die Tests über den AppHost sehen nur die Header, nicht, was der Browser blockiert.

## Entwicklung

`npm start` in `src/admin` startet `ng serve` unter `http://localhost:4200` und lädt die Seite bei jeder Änderung neu. Dort gibt es kein nginx und damit auch keine CSP: Was sie blockiert, zeigt erst der gebaute Container.

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| Eigene App statt Teil der Website | Die Website kommt ohne JavaScript aus, weil das Geheimnis einer Einladung im Fragment ihrer Adresse steht ([website.md](website.md#sicherheit)). Skripte und Anmeldung unter derselben Adresse weichten diesen Schutz auf. |
| nginx-Container wie bei der Website | Verworfen: YARP bzw. `PublishAsStaticWebsite`, denn YARP in Aspire kann keine Header setzen und damit keine CSP ([website.md](website.md#entscheidungen)). |
| Auch lokal das gebaute Image statt `ng serve` im AppHost | So prüfen die Tests über den AppHost genau das Image, das Dev deployt. Mit `ng serve` fiele ein Fehler in `Dockerfile` oder `nginx.conf` erst in Dev auf. Zum Entwickeln gibt es `npm start`. |
| Build-Argumente statt Umgebungsvariablen zur Laufzeit | Aspire übergibt einem Container lokal Adressen mit dem Host `aspire.dev.internal`, die der Browser nicht erreicht. Als Build-Argument stimmt `GetPublicUrl()` lokal und in Azure. Aspire baut das Image ohnehin bei jedem Deploy und je Umgebung. |
| Kein Inlining von kritischem CSS (`inlineCritical: false`) | Angular schreibt sonst ein `<style>` und ein Inline-Skript in die `index.html`. Die CSP blockiert beide, und die Seite erscheint ohne Styles. |
| Keine Styles an Komponenten, nur Tailwind | Angular fügt sie zur Laufzeit als `<style>` ein, die CSP blockiert sie still. Verworfen: `'unsafe-inline'` und eine Nonce je Antwort, beides lockert die CSP ohne Not. |
| Nur Biome, kein ESLint | Ein Linter wie in `src/auth` und `src/website`, die Templates prüft der Compiler von Angular beim Build streng. `angular-eslint` brächte rund 100 weitere Pakete. Biome unterstützt Angular noch nicht offiziell ([biomejs/biome#9513](https://github.com/biomejs/biome/issues/9513)): Es prüft nur Templates in `.html`-Dateien, scheitert an `<` in Ausdrücken, und sein Formatter für HTML bleibt aus, weil er `@switch` und `@let` zerstört. Die Regel `useValidAnchor` ist aus, weil sie `routerLink` nicht kennt und jeden solchen Link ohne `href` meldet. |
| TypeScript 6 statt 7 | `@angular/build` und `@angular/compiler-cli` 22.3 akzeptieren nur TypeScript 6.0 (`src/auth` nutzt 7). |
| `noindex` als Header statt Meta-Tag oder `robots.txt` | Der Header gilt für jede Antwort, nicht nur für HTML. Eine `robots.txt` mit Verbot hielte Suchmaschinen davon ab, das `noindex` zu lesen. |
| Kein `WithTelemetry` für `admin` | nginx hat kein OpenTelemetry, Access-Logs sind aus. |
| 0 Replikate im Leerlauf | Kosten. Den Kaltstart merken nur die wenigen, die den Admin-Bereich nutzen. |
