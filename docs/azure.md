# Aspire und Azure

Betriebsdoku (Einrichtung, Deploy-Ablauf): [BackOffice, docs/03_Betrieb/Deployment.md](https://github.com/Murmli/BackOffice/blob/main/docs/03_Betrieb/Deployment.md).

## Umgebungen und Deploy

- Umgebungen heißen `azure-<name>`, derzeit `azure-dev` in `rg-murmli-dev`.
- Dev deployt nur `deploy-backend.yml` über das GitHub-Environment `development` (nur `main`): OIDC als Managed Identity mit Contributor und einem auf AcrPull beschränkten RBAC Administrator auf `rg-murmli-dev`.
- `deploy-backend.yml` liest die Aspire-CLI-Version aus dem `Sdk`-Attribut des AppHost-csproj.
- Die Basis der Einladungslinks ([api.md](api.md#teilen)) steht je Umgebung als `Sharing:InvitationLinkBaseAddress` in `appsettings.azure-<name>.json` (in Dev `https://dev.murmli.de`, lokal ebenso aus `appsettings.Development.json`), nie in `appsettings.json`. `WithInvitationLinks` (`Api/Extensions.cs`) reicht sie als `Sharing__InvitationLinkBaseAddress` an `api`; fehlt sie, bricht der AppHost ab (`GetRequiredConfigurationValue` in `Configuration/ConfigurationExtensions.cs`, wie bei `Apple:BundleIdentifier` und `Google:WebClientId`).
- Die Images von `api`, `auth`, `product-import`, `website` und `admin` tragen den Tag `<Run-Nummer>-<kurzer Commit-SHA>` (etwa `412-c631ea7`): `deploy-backend.yml` setzt `ContainerImage__Tag`, `WithContainerImageTag` (`ContainerImage/Extensions.cs`) übernimmt ihn. Beim Aufruf aus `ci.yml` ist es die Run-Nummer des CI-Laufs, beim manuellen Start die von „Deploy backend“. Ohne `ContainerImage:Tag`, also bei einem lokalen Deploy, bleibt Aspires Tag `aspire-deploy-<Zeitstempel>`.
- Das Image von `api` braucht Zeitzonendaten, weil der Admin-Bereich den Verbrauch der KI nach deutschen Tagen zählt ([ai.md](ai.md#auswertung)). Das Basis-Image, das das SDK von selbst wählt, enthält sie (`mcr.microsoft.com/dotnet/aspnet:11.0`, geprüft am 2026-12-25). Nie auf eine Variante mit `alpine` wechseln und auf `chiseled` nur mit `-extra` (`ContainerBaseImage`, `ContainerFamily`): Sonst fehlt `Europe/Berlin`, die API startet trotzdem, und erst die Auswertung scheitert mit 500. Die Tests in der CI merken das nicht, dort läuft die API als Prozess und nicht aus dem Image.

## Secret-Parameter

`better-auth-secret`, `auth-service-key`, `initial-admins`, `sign-in-with-apple-key` und `sign-in-with-apple-key-id` (Bedeutung: [authentication.md](authentication.md#konfiguration)), `billing-defaults` (Standards der Einstellungen zu Abo und Credits, [billing.md](billing.md#standards)), `anthropic-api-keys` und `anthropic-model` (Startwerte für die Schlüssel des KI-Anbieters, durch Komma getrennt, und für das Modell jeder Aktion der KI, [ai.md](ai.md#einstellungen)), `revenuecat-api-key`, `revenuecat-project-id`, `revenuecat-webhook-authorization`, `revenuecat-webhook-signing-secret` (Zugang zu RevenueCat und Prüfung seiner Ereignisse, [billing.md](billing.md#anbindung-an-revenuecat)) und `data-protection-certificate` ([Zertifikat des Schlüsselbunds](#zertifikat-des-schlüsselbunds)) sind AppHost-Parameter mit `secret: true`, in Azure je ein Container-App-Secret.

- Dev: GitHub-Secrets `BETTER_AUTH_SECRET`, `AUTH_SERVICE_KEY`, `INITIAL_ADMINS`, `SIGN_IN_WITH_APPLE_KEY`, `SIGN_IN_WITH_APPLE_KEY_ID`, `BILLING_DEFAULTS`, `ANTHROPIC_API_KEYS`, `ANTHROPIC_MODEL`, `REVENUECAT_API_KEY`, `REVENUECAT_PROJECT_ID`, `REVENUECAT_WEBHOOK_AUTHORIZATION`, `REVENUECAT_WEBHOOK_SIGNING_SECRET` und `DATA_PROTECTION_CERTIFICATE` im Environment `development`, `ci.yml` reicht sie ausdrücklich an `deploy-backend.yml`. Ein fehlendes Secret käme als leerer String an, den Aspire akzeptiert, deshalb bricht `deploy-backend.yml` vorher ab. Nur `INITIAL_ADMINS`, `ANTHROPIC_API_KEYS` und `ANTHROPIC_MODEL` dürfen fehlen: Der AppHost macht daraus `none` (`AddOptionalSecretParameter` in `Configuration/ConfigurationExtensions.cs`), denn ein leeres Secret lehnt Container Apps ab (`ContainerAppSecretInvalid`, bekannt nur aus fremden Fehlerberichten). Fehlen die beiden zu Sign in with Apple, macht der AppHost ebenso `none` daraus, damit `auth` lokal ohne sie startet, der Deploy verlangt sie trotzdem.
- `BILLING_DEFAULTS` ist JSON und gehört in eine Zeile: GitHub maskiert ein mehrzeiliges Secret Zeile für Zeile, eine Zeile nur mit `{` machte die Logs unlesbar. Ein neuer Wert erreicht die API erst mit dem nächsten Deploy.
- `ANTHROPIC_API_KEYS` nennt einen oder mehrere Schlüssel in der Reihenfolge der Nutzung, durch Komma getrennt und in einer Zeile. Es wirkt nur in einer Datenbank, in der noch nie ein Schlüssel stand, danach zählen die Schlüssel aus dem Admin-Bereich ([ai.md](ai.md#schlüssel)). Nach jeder Änderung dort gleicht ein Mensch das Secret an und deployt, bevor jemand die Datenbank löscht ([ai.md](ai.md#schlüssel-ändern)). Ebenso `ANTHROPIC_MODEL`: Es wirkt nur bei Aktionen, für die noch kein Modell eingetragen ist ([ai.md](ai.md#modell-wechseln)).
- `INITIAL_ADMINS` nennt Personen, deren Konto beim Anlegen Zugang zum Admin-Bereich bekommt, durch Komma getrennt und in einer Zeile. Wie der Wert entsteht: [authentication.md](authentication.md#liste-der-umgebung).
- `INITIAL_ADMINS` und die Secrets zu Sign in with Apple ([apple.md](apple.md#schlüssel-für-sign-in-with-apple)), Anthropic und RevenueCat legt nur ein Mensch an, ein neuer Wert erreicht `auth` bzw. die API mit dem nächsten Deploy.
- Lokal und in Tests: [AGENTS.md](../src/backend/AGENTS.md#aspire-und-azure).

### Zertifikat des Schlüsselbunds

`data-protection-certificate` verschlüsselt den [Schlüsselbund](database.md#schlüsselbund) in der Datenbank: eine PKCS#12-Datei mit einem privaten RSA-Schlüssel und ohne Passwort, als Base64 in einer Zeile. Fehlt sie oder ist sie unbrauchbar, startet die API nicht (`KeyRingOptionsValidator`), die Meldung nennt nur die Einstellung.

Ein Mensch legt das Zertifikat an, vor dem ersten Deploy, der es braucht:

```zsh
cd "$(mktemp -d)"
openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes -subj "/CN=murmli-dev-data-protection" -keyout key.pem -out cert.pem
openssl pkcs12 -export -inkey key.pem -in cert.pem -certpbe AES-256-CBC -keypbe AES-256-CBC -macalg sha256 -passout pass: -out certificate.p12
base64 -i certificate.p12 | tr -d '\n' > certificate.txt
gh secret set DATA_PROTECTION_CERTIFICATE --env development --repo Murmli/MurmliV2 < certificate.txt
```

Danach legt er `certificate.p12` im Passwortmanager ab, denn GitHub zeigt ein Secret nie wieder an, und löscht den Ordner. Aus der Datei entsteht das Secret mit den letzten beiden Befehlen jederzeit neu.

- Ein Ablaufdatum wirkt nicht: Data Protection prüft es weder beim Ver- noch beim Entschlüsseln (ausprobiert am 2026-12-27 mit einem abgelaufenen Zertifikat).
- Ein anderes Zertifikat macht alles unlesbar, was mit dem bisherigen Schlüsselbund verschlüsselt ist. Deshalb nur wechseln, wenn es verloren oder in fremde Hände geraten ist. Im zweiten Fall bleibt das bisherige im Passwortmanager, solange es Sicherungen aus seiner Zeit gibt ([Sicherung einspielen](#sicherung-einspielen)).
- Ist es verloren, legt ein Mensch ein neues an und deployt. Die API startet damit, lässt die alten Zeilen des Schlüsselbunds stehen und legt einen neuen Schlüssel an, beim ersten Start rund 2 s langsamer und mit Fehlern und Warnungen von `Microsoft.AspNetCore.DataProtection` zu den unlesbaren Schlüsseln im Log. Enthielt der Schlüsselbund schon den Nachfolger des damaligen Schlüssels, wiederholt sich das wenige Tage später noch einmal, sobald dieser gelten sollte: Das neue Zertifikat ist trotzdem in Ordnung. Alles, was verschlüsselt gespeichert war, trägt ein Mensch danach neu ein, derzeit die Schlüssel des KI-Anbieters: Der Admin-Bereich zeigt sie als nicht lesbar, sie lassen sich dort entfernen und neu anlegen.
- Laufen beim Wechsel alte und neue Revision nebeneinander, liest keine den neuen Schlüssel der anderen.

## Custom Domain

Der AppHost hängt eigene Domains per `WithCustomDomain` (`CustomDomain/Extensions.cs`, ruft `ConfigureCustomDomain`) an Container Apps: `api.dev.murmli.de` an `api`, `id.dev.murmli.de` an `auth`, `dev.murmli.de` an `website`, `admin.dev.murmli.de` an `admin`. Die Parameter heißen `<app>-custom-domain` und `<app>-certificate-name`. Er legt sie nur im Publish-Mode an, sonst fragt `aspire run` nach Werten. Die Werte stehen in `appsettings.azure-dev.json`, sie sind nicht geheim. Den Zertifikatsnamen übergibt der AppHost als festen Wert aus `Parameters:<app>-certificate-name` (leer, wenn er fehlt): Aspire 13.6.5 wertet einen leeren Wert unter `Parameters:<name>` als fehlend (`MissingParameterValueException`), ein Deploy ohne Interaktion scheitert dann. Ein leerer Zertifikatsname erzeugt eine deaktivierte Bindung (`bindingType` `Disabled`), ein gesetzter eine Bindung per SNI an das gleichnamige Managed Certificate der Umgebung.

Ein Managed Certificate lässt sich erst anlegen, wenn der Hostname an der App hängt. Eine neue Domain braucht deshalb zwei Deploys:

1. Ein Mensch legt die DNS-Einträge an: CNAME auf die Standard-Domain der App und TXT `asuid.<Hostname ohne Zone>` mit der Verification-ID. Beide Werte stehen fest, bevor es die App gibt: Ihre Standard-Domain ist `<app>.<Standard-Domain der Umgebung>` (`az containerapp env list -g <Ressourcengruppe> --query "[0].properties.defaultDomain" -o tsv`). Die Verification-ID ist für alle Apps der Umgebung gleich (derzeit `api`, `auth`, `website` und `admin`) und lässt sich an einer bestehenden ablesen (`az containerapp show -n <bestehende App> -g <Ressourcengruppe> --query properties.customDomainVerificationId -o tsv`).
2. Deploy mit leerem Zertifikatsnamen, der Hostname hängt ohne Zertifikat an der App.
3. Ein Mensch legt im Portal an der App unter „Custom domains“ per „Add binding“ das Managed Certificate an.
4. Deploy mit dessen Namen als Zertifikatsname.

Bis zum Deploy aus Schritt 4 setzt jeder Deploy die Bindung aus Schritt 3 wieder auf `Disabled`. Das Managed Certificate bleibt in der Umgebung, der Deploy aus Schritt 4 bindet es wieder.

Nach einer Neuanlage der Umgebung zuerst alle Zertifikatsnamen leeren, sonst verweist der Deploy auf Zertifikate, die es in der neuen Umgebung nicht gibt, dann ab Schritt 1 (neue Standard-Domain und Verification-ID). Bis zum Deploy aus Schritt 4 scheitert jede Anmeldung: Im Publish-Mode ist der Issuer der JWTs (`BETTER_AUTH_URL`, `ValidIssuer` und `MetadataAddress` der API) `https://<auth-custom-domain>` (`GetPublicUrl` in `CustomDomain/Extensions.cs`), ohne Zertifikat lädt die API über `jwks_uri` keine Signaturschlüssel.

## Anmeldung beim Deploy (Aspire 13.6.5)

- Aspire meldet sich nur über die `az`-Session an, `AZURE_CLIENT_ID`, `AZURE_FEDERATED_TOKEN_FILE` und Workload Identity wirken nicht.
- Die OIDC-Assertion gilt nur fünf Minuten, deshalb holt der Workflow die Tokens direkt nach dem Login ([microsoft/aspire#19560](https://github.com/microsoft/aspire/issues/19560)). Resource-Strings mit `/` am Ende verfehlen den Cache, eine fehlende Audience endet in AADSTS700024.

## Aufräumen des Abgleichs

Abgelaufene Löschmarkierungen, Kommando-IDs und Einladungen entfernt der Hintergrunddienst `SyncCleanupService` in der API ([sync.md](sync.md#aufbewahrung-und-aufräumen)), ohne eigene Ressource; derselbe Lauf schließt hängengebliebene Kontolöschungen ab ([authentication.md](authentication.md#konto-löschen)). Er läuft eine Minute nach jedem Start der API und danach alle 24 Stunden, solange die Instanz läuft. In Dev, wo die API auf null Instanzen herunterfährt, läuft er also bei jedem Kaltstart und täglich nur während der Nutzung; ohne Nutzung wächst dort nichts nach. Mehrere Instanzen und die Revisionen eines Deploys stören sich nicht, die Lease in `sync.cleanup_lease` lässt höchstens einen Lauf zu. `Sync:Cleanup:Enabled=false` schaltet ihn ab; derzeit setzt keine Umgebung einen `Sync:Cleanup:*`-Wert.

## Verbindungen der Datenbank

Das Pool-Maximum der API steht je Umgebung als `Database:MaxPoolSize` in `appsettings.azure-<name>.json` (in Dev 10), nie in `appsettings.json`: Eine neue Umgebung erbte sonst den Wert von Dev. `WithDatabasePool` (`Api/Extensions.cs`) reicht ihn als `Database__MaxPoolSize` an `api`; fehlt er, bleibt der Standard von Npgsql (100), so bei `aspire run` und in den Aspire-Tests ([database.md](database.md#verbindungspool)). Eine weitere Umgebung, etwa Produktion, setzt ihren eigenen Wert in ihrer `appsettings.azure-<name>.json`.

Der Wert folgt aus den Verbindungen, die der Server Anwendungen erlaubt (Burstable B1ms: 35, [#140](https://github.com/Murmli/MurmliV2/issues/140)). Dagegen zählen:

1. je Instanz der API ihr Pool-Maximum (`Database:MaxPoolSize`) und eine Verbindung zum Mithören ([sync.md](sync.md#mithören)).
2. zwei Instanzen der API, auch bei `MaxReplicas = 1`: Bei jedem Deploy laufen die alte und die neue Revision kurz nebeneinander ([Herunterfahren](#herunterfahren)).
3. der Pool von `auth`: node-postgres mit seinem Standard von 10 Verbindungen, `src/auth/src/infrastructure/database.ts` setzt kein `max`.
4. der Produktimport, solange er läuft.
5. eine Reserve für die Wartung (eigener Zugang zur Datenbank, siehe Betriebsdoku).

Standardregel: 2 × (`Database:MaxPoolSize` + 1) + 10 (`auth`) + Produktimport + Reserve ≤ Verbindungen des Servers für Anwendungen. Messwerte, Faustregeln und Kosten stehen nur in [Murmli/BackOffice#18](https://github.com/Murmli/BackOffice/issues/18).

## Herunterfahren

Ersetzt oder entfernt Container Apps eine Revision, etwa bei einem Deploy, sendet es der API SIGTERM und beendet den Prozess nach `terminationGracePeriodSeconds` mit SIGKILL. Danach läuft es so ab:

1. SIGTERM löst `ApplicationStopping` aus. Jede Verbindung des Live-Kanals sendet `closing` mit `Sync:Live:ShutdownReconnectWindowSeconds` und endet ([sync.md](sync.md#dauer-und-herunterfahren)).
2. Kestrel nimmt keine neuen Verbindungen mehr an. Laufende Anfragen haben bis zur Zeitgrenze des Herunterfahrens der API Zeit, fest 60 s (`HostOptions.ShutdownTimeout`, gesetzt in `AddApi()` aus `HostApplicationBuilderExtensions.ShutdownTimeout`), danach bricht Kestrel sie ab.
3. `Sync:RequestDeadline` (45 s) bleibt unter dieser Zeitgrenze, sonst startet die API nicht (`SyncRequestDeadlineValidator`, `ValidateOnStart`). Eine Anfrage an `/v1/sync`, die beim SIGTERM läuft, endet also vorher, mit Antwort oder 503.
4. `terminationGracePeriodSeconds` der Container App `api` ist 90 (`Api/Extensions.cs`, Standard von Container Apps: 30) und liegt über den 60 s, so trifft SIGKILL nie eine laufende Anfrage; der Rest bleibt für das Entsorgen des Hosts samt der zuletzt gepufferten Telemetrie (`await using var app` in `Program.cs`).

Während des Wechsels laufen alte und neue Revision nebeneinander, deshalb rechnet die Formel unter [Verbindungen der Datenbank](#verbindungen-der-datenbank) mit zwei Instanzen.

## Sicherung einspielen

Nach dem Einspielen einer Sicherung erneuert ein Mensch die Kennung der Datenbank mit `UPDATE sync.database_identity SET value = gen_random_uuid();` ([database.md](database.md#abgleich)), sonst verpassen Geräte Änderungen, deren Versionen ihr Token schon zu kennen glaubt. Außerdem vergleicht er `billing.settings` mit [Murmli/BackOffice#23](https://github.com/Murmli/BackOffice/issues/23) und korrigiert abweichende Einträge ([billing.md](billing.md#einen-wert-ändern)): Die Sicherung bringt alte Werte zurück, ohne dass ein Fehler im Log darauf hinweist. Ebenso prüft er, wer Zugang zum Admin-Bereich hat, und entzieht ihn jedem Konto, das ihn nicht mehr haben soll ([authentication.md](authentication.md#zugang-zum-admin-bereich)): Die Sicherung bringt auch einen entzogenen Zugang ohne Hinweis im Log zurück. Dasselbe gilt für entfernte Schlüssel des KI-Anbieters: Der Mensch vergleicht sie im Admin-Bereich mit denen, die beim Anbieter noch gelten, entfernt die übrigen und legt fehlende neu an ([ai.md](ai.md#schlüssel-ändern)). Auch die Modelle der KI sind danach die der Sicherung, er prüft sie dort ([ai.md](ai.md#modell-wechseln)). Buchungen zum Kontostand seit der Sicherung sind verloren ([billing.md](billing.md#löschung-und-sicherung)). Konten, die nach der Sicherung entstanden sind, kennt die API nicht mehr. Ihre Kunden bei RevenueCat bleiben bestehen: Zu ihnen gibt es keinen [Löschvermerk für RevenueCat](billing.md#löschvermerk-für-revenuecat), die API schreibt die Konto-ID nur ins Log (`RevenueCatCustomerUnknown`), sobald ein Ereignis sie nennt. Die Schlüssel im [Schlüsselbund](database.md#schlüsselbund) der Sicherung liest die API nur mit dem Zertifikat, das galt, als sie entstanden: Ist seitdem ein anderes im Secret, setzt der Mensch vorher das damalige wieder ein, sonst ist wie bei einem verlorenen [Zertifikat](#zertifikat-des-schlüsselbunds) alles damit Verschlüsselte unlesbar. Den Zugang zur Datenbank beschreibt die Betriebsdoku (oben, Abschnitt „Eigener Zugang zur Datenbank“).

## Entscheidungen

| Entscheidung | Grund |
| --- | --- |
| `aspire run`/`dotnet test` nur mit lokalen Ressourcen | Sonst legen sie echte Azure-Ressourcen an. |
| Subscription-ID nur als Secret | Das Repo ist öffentlich. |
| `Azure:*`-Werte nur in `appsettings.azure-<name>.json` | Sonst bindet sie auch `aspire run`. |
| Pool-Maximum der API je Umgebung, gerechnet mit zwei Instanzen | Während eines Deploys halten alte und neue Revision je einen eigenen Pool. Verworfen: die Verbindungen der alten Revision beim SIGTERM freigeben (die Datenquelle von EF Core ist nur über interne API erreichbar, und `NpgsqlDataSource.Clear()` schließt nur freie Verbindungen), ein fester Wert in `appsettings.json` (gälte für jede Umgebung). |
| Feste Zeitgrenze des Herunterfahrens der API (60 s) statt einer Einstellung | Sie bildet mit `terminationGracePeriodSeconds` im AppHost ein gekoppeltes Paar, das sich nur gemeinsam ändern lässt; eine Einstellung je Umgebung könnte über die Wartezeit von Container Apps wachsen, ohne dass der AppHost folgt. `Sync:RequestDeadline` prüft die API beim Start gegen sie. |
| `terminationGracePeriodSeconds` 90 statt des Standards 30 | Mit 30 s träfe SIGKILL Anfragen an `/v1/sync`, die bis zu `Sync:RequestDeadline` (45 s) laufen; der Standard von `HostOptions.ShutdownTimeout` (30 s) hätte sie schon vorher abgebrochen. |
| Zertifikat des Schlüsselbunds legt nur ein Mensch an, ohne Einstellung für ein früheres | Es darf weder ins Repo noch in die Datenbank, die es schützt, und der AppHost erzeugte bei jedem Deploy ein anderes. `UnprotectKeysWithAnyCertificate` könnte zusätzlich ein früheres lesen. Verworfen, weil sich alles damit Verschlüsselte neu eintragen lässt und ein zweites Secret für einen seltenen Fall zu pflegen wäre. |
| Custom Domain im AppHost statt nur im Portal | Jeder Deploy wendet die Container App vollständig neu an und entfernt eine nur im Portal angelegte Domain samt Bindung. |
| Bis zu zwei Wiederholungen von `aspire deploy` | Aspire provisioniert pro App mit Datenbankzugriff (derzeit `api`, `auth`, `product-import`) parallel ein eigenes Postgres-Admin-Modul, Flexible Server lehnt das mitunter mit `ServerIsBusy` ab. Eine Wiederholung nutzt den Deploy-Stand auf dem Runner und wiederholt nur gescheiterte Module. |
| Image-Tag aus Run-Nummer und Commit-SHA | Aspires Tag `aspire-deploy-<Zeitstempel>` lässt sich keinem CI-Lauf zuordnen. Jeder eigene Push-Callback ersetzt ihn durch `latest`, deshalb registriert der AppHost den Tag nur, wenn er gesetzt ist. Re-runs und die Wiederholungen von `aspire deploy` pushen denselben Tag erneut, für denselben Commit unschädlich. |
| `shell: bash` am Step „Deploy“ | Ohne startet der Runner `bash -e` ohne `-o pipefail`, der Step meldete dann ein gescheitertes `git ls-remote` als „Skipped“ und endete grün. |
| `~/.aspire/deployments` nie cachen oder hochladen | Enthält Subscription und Ressourcen-IDs. |
| Rollenzuweisungen und Resource Provider erst nach Vorbereitung in Azure | Sonst scheitert der Deploy. Application Insights braucht `Microsoft.Insights`, ein Mensch registriert ihn vor dem ersten Deploy. |
| Registry im RBAC-Modus | Verworfen: ABAC-Modus, dort scheitern Push und Pull. |
| Ressourcennamen und Naming-Schema bleiben | Eine Umbenennung legt neue, leere Ressourcen an. Aspire löscht beim Deploy nie etwas, die alten kosten weiter. |
| Gemeinsame Identity `backend-identity` | Aspire macht jede Identity zu einem eigenen Postgres-Entra-Admin mit eigener Rolle, Tabellen gehören der migrierenden Rolle. Verworfen: getrennte Identities, gegenseitiger Zugriff ginge nur über Azure-spezifisches Verhalten von `azure_pg_admin` und wäre lokal nicht testbar. Auch `auth` hat sie, sein Modul `auth-roles-postgres` gleicht denen der anderen Apps (derselbe Principal) und brauchte keine Vorbereitung in Azure. |
| Ausgeschlossene Azure-Features | Preview oder Zusatzkosten. |
| Aufräumen des Abgleichs als Hintergrunddienst in der API | Keine neue Ressource und kein neuer Ressourcenname, kein weiteres Postgres-Admin-Modul je Deploy (`ServerIsBusy`), kein eigener Verbindungspool, der gegen die Verbindungen des Servers zählt ([Verbindungen der Datenbank](#verbindungen-der-datenbank)). Dass er in Dev nur läuft, während die API läuft, ist unschädlich, ohne Nutzung wächst nichts nach. Verworfen: geplanter Container-Apps-Job. |

Verworfene Wege für Telemetrie (OpenTelemetry-Agent der Umgebung, OTLP-Aufnahme von Azure Monitor): [telemetry.md](telemetry.md#entscheidungen).
