# Website

Pfade gelten ab dem Wurzelordner des Repos, wo nichts anderes steht. Die allgemeinen Regeln stehen in der [AGENTS.md](../../AGENTS.md) dort.

## Lokale Checks

Dieselben Checks wie in der CI:

- Website (`src/website`): `npm ci`, `npm run check`.

## Regeln

Hintergrund und Entscheidungen: [docs/website.md](../../docs/website.md)

- Die Website (`src/website`) ist rein statisch (Astro, `output: "static"`) und läuft nur über nginx aus `src/website/Dockerfile` (`nginx.conf` als `conf.d/default.conf`), nie über YARP oder `PublishAsStaticWebsite`.
- Kein JavaScript (kein `<script>`, keine Client-Direktiven, keine Event-Handler-Attribute), nichts von fremden Servern (Schriften, Bilder, Skripte, Analytics), kein Tracking, keine Inline-Styles. Die CSP in `nginx.conf` nie lockern: Das Geheimnis einer Einladung steht im Fragment von `/invite`.
- Seiten nur unter `src/website/src/pages/[locale]/` (außer `404.astro` und den Endpunkten unter `.well-known/`), Texte immer in `de` und `en` in `src/website/src/translations.ts`. Die Sprache von `/` und `/invite` wählt `nginx.conf` per `Accept-Language`, nie per Weiterleitung. `/invite` und die Dateien unter `/.well-known/` antworten nie mit einer Weiterleitung, die AASA-Datei immer als `application/json`. Die Seite `/invite` verlinkt keine eigenen Seiten (das Fragment ginge verloren).
- Die Werte der Dateien unter `/.well-known/` nur aus den Build-Variablen `APPLE_APP_ID`, `ANDROID_APPLICATION_ID` und `ANDROID_CERTIFICATE_FINGERPRINTS` (`astro:env`), nie fest in `src/website`. Sie setzt nur `AddWebsite` (`src/backend/Murmli.Backend.Aspire/Website/Extensions.cs`) als Build-Argumente aus `Apple:TeamId` und `Apple:BundleIdentifier`, `Android:ApplicationId` und `Android:CertificateFingerprints`.
- Kommt für eine Android-App ein Signaturschlüssel hinzu oder ändert er sich, seinen SHA-256 in derselben Änderung in `Android:CertificateFingerprints` ihrer Umgebung eintragen ([docs/website.md](../../docs/website.md#wenn-sich-ein-wert-ändert)).
- Die Node-Version in `src/website/.nvmrc` und im Basis-Image des `Dockerfile` gleich halten, beide nur als Major.
