# Website

Statische Platzhalterseite für Murmli V2, in Dev die Container App `website`. Ihre Custom Domain ist `dev.murmli.de` ([azure.md](azure.md#custom-domain)). Sie liefert die Dateien für Einladungslinks der App (`https://dev.murmli.de/invite#<Geheimnis>`): die Zuordnungen für Universal Links (iOS) und App Links (Android) sowie die Seite `/invite`, die der Browser zeigt, wenn die App den Link nicht öffnet. Wie die App die Links annimmt: [app.md](app.md#links-öffnen-die-app).

## Aufbau

- Astro in `src/website` mit `output: "static"`, ausgeliefert von nginx aus `src/website/Dockerfile`. `nginx.conf` ersetzt dort `conf.d/default.conf`, die `nginx.conf` des Images bleibt.
- Seiten unter `src/pages/[locale]/` je für `de` und `en`: die Startseite (`index.astro`) mit dem Link auf Version 1 und der Sprachwahl, die Einladungsseite (`invite.astro`) ohne Links. Dazu eine zweisprachige 404-Seite (`src/pages/404.astro`). Alle Texte stehen in `src/translations.ts`, der Typ verlangt jeden Text in beiden Sprachen.
- Einladungslinks brauchen drei Pfade: `/invite` (Seite in der Sprache aus [Sprache](#sprache)), `/.well-known/apple-app-site-association` (ohne Endung, als `application/json`), die `/invite` der App `APPLE_APP_ID` zuordnet, und `/.well-known/assetlinks.json`, die die Domain für das Paket `ANDROID_APPLICATION_ID` mit den SHA-256-Fingerabdrücken aus `ANDROID_CERTIFICATE_FINGERPRINTS` (durch Kommas getrennt) freigibt. Beide Dateien erzeugen Endpunkte unter `src/pages/.well-known/` beim Build.
- `APPLE_APP_ID`, `ANDROID_APPLICATION_ID` und `ANDROID_CERTIFICATE_FINGERPRINTS` sind Pflichtfelder in `astro:env` (`astro.config.mjs`) und werden beim Build gelesen, fehlt einer, bricht `astro build` ab. Im Docker-Build kommen sie per `--build-arg`.

## Sprache

`/` und `/invite` (auch `/invite/`) liefern die deutsche oder englische Seite ohne Weiterleitung unter derselben Adresse aus, mit `Vary: Accept-Language` und `Content-Language`. nginx wählt Deutsch, wenn `Accept-Language` mit Deutsch beginnt (`de`, `de-DE`, …), sonst Englisch, auch ohne Header. Gewichtungen (`q`) wertet es nicht aus. Fest auf eine Sprache zeigen `/de/` und `/en/` (ebenso `/de/invite/` und `/en/invite/`), die Sprachwahl der Startseite verlinkt sie. Alle gebauten Dateien haben dieselbe Änderungszeit (die Startseiten auch dieselbe Größe), nginx beantwortete eine Revalidierung deshalb sonst mit 304 in der anderen Sprache. `/` und `/invite` senden daher kein `ETag` und ignorieren `If-Modified-Since` (`etag off`, `if_modified_since off`), eine Revalidierung liefert immer die Seite in der aktuellen Sprache.

## Sicherheit

- Kein JavaScript: Das Geheimnis einer Einladung steht im Fragment von `/invite`, das der Browser nie an den Server schickt. Ohne Skript liest es auch auf der Seite niemand.
- Nichts von fremden Servern: keine Schriften, Bilder, Skripte oder Analytics. Einziger Link nach außen ist der auf Version 1 (`https://www.murmli.de`) auf der Startseite.
- nginx setzt an jeder Antwort, auch an 404, die CSP `default-src 'none'; img-src 'self'; style-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'` sowie `Referrer-Policy: no-referrer` und `X-Content-Type-Options: nosniff`. Mit `add_header_inherit merge` (ab nginx 1.29.3) behalten Locations mit eigenen Headern diese. Die CSP verhindert auch eingeschleuste Skripte.
- Keine Access-Logs (`access_log off`), deshalb keine IP-Adressen in den Logs.

## Deploy und Werte

`AddWebsite` in `Website/Extensions.cs` des AppHost baut das Image aus `src/website/Dockerfile` mit den Build-Variablen aus der Konfiguration des AppHost (`appsettings.Development.json` und `appsettings.azure-<name>.json`): `APPLE_APP_ID` aus `Apple:TeamId` und `Apple:BundleIdentifier`, `ANDROID_APPLICATION_ID` aus `Android:ApplicationId` und `ANDROID_CERTIFICATE_FINGERPRINTS` aus der Liste `Android:CertificateFingerprints`. Fehlt einer der Werte oder ist er leer, startet der AppHost nicht. In Azure läuft die Website als Container App mit 0 bis 1 Replikaten, 0,25 CPU und 0,5 Gi Speicher, den Health-Check auf `/` gibt es nur lokal. `aspire run` und `dotnet test` bauen das Image lokal.

### Wenn sich ein Wert ändert

- Neuer oder weiterer Signaturschlüssel einer Android-App: seinen SHA-256 in `Android:CertificateFingerprints` der Umgebung ergänzen. Dort stehen alle Schlüssel, die die Play Console unter „App-Integrität“ nennt: die App-Signaturschlüssel samt „Previous app signing keys“ (Play signiert ältere Android-Versionen weiter damit), der Upload-Schlüssel und der Schlüssel der internen App-Freigabe. Einen Schlüssel erst entfernen, wenn kein installierter Build mehr mit ihm signiert ist. Upload-Schlüssel ersetzen: [google-play.md](google-play.md#upload-schlüssel-erzeugen-oder-ersetzen).
- Neue Bundle- oder App-ID: `Apple:BundleIdentifier` (gilt auch für Sign in with Apple in `auth`) bzw. `Android:ApplicationId` ändern.
- Neues Team bei Apple: `Apple:TeamId` ändern.

Änderungen wirken mit dem nächsten Deploy. Apple holt die AASA-Datei über sein CDN und hält sie zwischen (bis etwa einen Tag), Geräte prüfen erneut bei Installation oder Update der App.

### Einladungslink öffnet die App unter iOS nicht

Fragt Apples CDN die AASA-Datei ab, während die Website schläft, bricht es ab (`SWCERR00301 Timeout`) und behält den Fehlschlag bis zu einer Stunde, jeder Knoten für sich. Ein iPhone, das die App in dieser Zeit installiert, übernimmt die Zuordnung nicht und versucht es erst Stunden später erneut. Abhilfe:

1. Die Website wach halten, bis das CDN die Datei liefert:

   ```bash
   until curl -sf 'https://app-site-association.cdn-apple.com/a/v1/dev.murmli.de'; do
     curl -s -o /dev/null 'https://dev.murmli.de/'
     sleep 60
   done
   ```

2. Dieselbe CDN-Adresse in Safari auf dem iPhone öffnen, es kann einen anderen Knoten erreichen. Erst weitermachen, wenn auch dort JSON erscheint.
3. Die App löschen und neu installieren.

Kommt die Datei an und der Link öffnet trotzdem den Browser, steht der Grund im Sysdiagnose des iPhones in `swcutil_show.txt` ([TN3155](https://developer.apple.com/documentation/technotes/tn3155-debugging-universal-links)).

## Lokal prüfen

In `src/website` mit Node aus `.nvmrc` (`npm run check` braucht die Build-Variablen nicht):

```bash
npm ci
npm run check
```

Container bauen und starten, für einen lokalen Test genügen beliebige Werte:

```bash
docker build -t murmli-website --build-arg APPLE_APP_ID=TEAMID.de.murmli.app.dev --build-arg ANDROID_APPLICATION_ID=de.murmli.app.dev --build-arg ANDROID_CERTIFICATE_FINGERPRINTS=AA:AA,BB:BB .
docker run --rm -p 8080:8080 murmli-website
```

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| nginx statt YARP bzw. `PublishAsStaticWebsite` | YARP in Aspire 13.6.5 liefert Dateien ohne Endung (die AASA-Datei) gar nicht aus, kann keine Header setzen und fällt für unbekannte Pfade auf `index.html` zurück. |
| Kein JavaScript | Das Geheimnis im Fragment von `/invite` bleibt für die Seite unlesbar, die CSP erzwingt das. |
| Sprache per `Accept-Language` ohne Weiterleitung | Links bleiben `/invite`, das Fragment bleibt erhalten, und Apple und Google bekommen keine Weiterleitung zu sehen. |
| Ohne `ETag` und ohne Prüfung von `If-Modified-Since` auf `/` und `/invite` | Alle gebauten Dateien haben dieselbe Änderungszeit (die Startseiten auch dieselbe Größe), nginx beantwortete eine Revalidierung sonst mit 304 in der anderen Sprache. Mit `etag off` und `if_modified_since off` liefert eine Revalidierung immer die Seite in der aktuellen Sprache. |
| Keine Sprachwahl und keine Links auf eigene Seiten auf `/invite` | Jeder Wechsel auf eine andere Seite verliert das Fragment mit dem Geheimnis. Store-Links gibt es in Dev nicht öffentlich (TestFlight und interner Test nur für eingeladene Tester). |
| Kein Button „In Murmli öffnen“ auf `/invite` | Ein Link auf denselben Host öffnet unter iOS die App nicht, und jeder Link verliert das Fragment mit dem Geheimnis. Ein anderer Host oder ein eigenes URL-Schema bräuchte deshalb JavaScript, das es liest, und ein eigenes Schema kann auch eine fremde App registrieren. Stattdessen nennt die Seite das Einfügen des Links in der App ([app.md](app.md#scannen-und-einfügen)). |
| TypeScript 6 statt 7 | `@astrojs/check` 0.9.12 akzeptiert nur TypeScript 5 und 6 (`src/auth` nutzt 7). |
| Gleitende Tags `node:26-alpine` und `nginx/nginx-unprivileged:1.30-alpine` | Ohne Dependabot zieht so jeder Deploy den aktuellen Patch. Der Node-Major entspricht `.nvmrc`. |
| Keine Access-Logs | Keine IP-Adressen in Log Analytics, spart Volumen gegen die tägliche Obergrenze. |
| Stylesheets als Dateien (`build.inlineStylesheets: "never"`) | Die CSP braucht kein `'unsafe-inline'`. |
| Eigenes Verzeichnis `/usr/share/nginx/website` statt `/usr/share/nginx/html` | Das Image bringt dort eine eigene `index.html` und `50x.html` mit, die sonst mit ausgeliefert würden. |
| Build-Variablen statt Umgebungsvariablen zur Laufzeit | Die Ausgabe ist statisch, Aspire baut das Image bei jedem Deploy und je Umgebung. |
| Team-ID in den appsettings statt als Secret | Sie steht ohnehin öffentlich in der AASA-Datei. |
| Kein `WithTelemetry` für `website` | nginx hat kein OpenTelemetry, Access-Logs sind aus. |
| 0 Replikate im Leerlauf | Kosten, für Dev hinnehmbar, für Produktion neu bewerten. Bekannte Folge (Stand 2026-12-28): Ein Kaltstart dauert länger, als Apples CDN auf die AASA-Datei wartet, Einladungslinks öffnen unter iOS dann den Browser statt der App ([Abhilfe](#einladungslink-öffnet-die-app-unter-ios-nicht)). Mit `MinReplicas = 1` trat das nicht mehr auf. |
| `css-what` per `overrides` auf 8.1.0 | `svgo` 4.1.0 (über `astro`) und sein `css-select` 6.0.0 verlangen `css-what` ^7, 7.x hat keinen Fix für [GHSA-2xp8-p559-r942](https://github.com/advisories/GHSA-2xp8-p559-r942), [GHSA-4x64-245j-54h4](https://github.com/advisories/GHSA-4x64-245j-54h4) und [GHSA-9j36-46c5-8qff](https://github.com/advisories/GHSA-9j36-46c5-8qff). Die Schnittstelle von 8.x entspricht der von 7.x, Node 26 lädt das reine ESM-Paket auch per `require`. Entfällt, sobald `svgo` und sein `css-select` `css-what` ab 8.1.0 verlangen. |
| `domutils` per `overrides` auf 4.1.2 | `css-select` 6.0.0 (über `svgo` 4.1.0 und `astro`) verlangt `domutils` ^3.2.2, 3.x hat keinen Fix für [GHSA-42h4-gpjh-8xhf](https://github.com/advisories/GHSA-42h4-gpjh-8xhf), [GHSA-5pwf-qwq7-cwxj](https://github.com/advisories/GHSA-5pwf-qwq7-cwxj), [GHSA-67qx-9g9r-35qr](https://github.com/advisories/GHSA-67qx-9g9r-35qr), [GHSA-f3vc-4w2g-4762](https://github.com/advisories/GHSA-f3vc-4w2g-4762), [GHSA-pvqx-4ghw-x6gp](https://github.com/advisories/GHSA-pvqx-4ghw-x6gp) und [GHSA-qx47-vpjg-465w](https://github.com/advisories/GHSA-qx47-vpjg-465w). 4.x exportiert `isTag` nicht mehr, der Standard-Adapter von `css-select` 6.0.0 scheitert damit. `svgo`, hier der einzige Nutzer von `css-select`, übergibt aber immer einen eigenen Adapter und ruft `domutils` nie auf. Node 26 lädt das reine ESM-Paket auch per `require`. Entfällt, sobald `svgo` `css-select` ab 7.0.0 verlangt, das `domutils` ^4.0.2 nutzt. |
