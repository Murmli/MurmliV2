<p align="center">
  <img src="src/app/assets/icons/murmli_logo_1024.png" alt="Murmli" width="120">
</p>

<p align="center">
  <a href="https://github.com/Murmli/MurmliV2/actions/workflows/ci.yml?query=branch%3Amain"><img src="https://github.com/Murmli/MurmliV2/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="https://dev.murmli.de"><img src="https://img.shields.io/github/deployments/Murmli/MurmliV2/development?label=Deployment%20Dev&logo=githubactions&logoColor=white" alt="Deployment Dev"></a>
  <a href="https://murmli.github.io/MurmliV2/"><img src="https://img.shields.io/website?url=https%3A%2F%2Fmurmli.github.io%2FMurmliV2%2F&label=Widgetbook&logo=flutter&logoColor=white&up_message=online&down_message=offline" alt="Widgetbook"></a>
  <br>
  <a href="https://github.com/Murmli/MurmliV2/blob/main/src/app/.fvmrc"><img src="https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fapp%2F.fvmrc&query=%24.flutter&label=Flutter&logo=flutter&logoColor=white&color=02569B" alt="Flutter"></a>
  <a href="https://github.com/Murmli/MurmliV2/blob/main/src/backend/global.json"><img src="https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fbackend%2Fglobal.json&query=%24.sdk.version&label=.NET&logo=dotnet&logoColor=white&color=512BD4" alt=".NET"></a>
  <a href="https://github.com/Murmli/MurmliV2/blob/main/src/backend/Murmli.Backend.Aspire/Murmli.Backend.Aspire.csproj"><img src="https://img.shields.io/badge/dynamic/xml?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fbackend%2FMurmli.Backend.Aspire%2FMurmli.Backend.Aspire.csproj&query=substring-after%28%2FProject%2F%40Sdk%2C%27%2F%27%29&label=Aspire&logo=dotnet&logoColor=white&color=512BD4" alt="Aspire"></a>
  <a href="https://github.com/Murmli/MurmliV2/blob/main/src/auth/.nvmrc"><img src="https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fauth%2F.nvmrc&query=%24&label=Node.js&logo=nodedotjs&logoColor=white&color=5FA04E" alt="Node.js"></a>
  <a href="https://github.com/Murmli/MurmliV2/blob/main/src/website/package.json"><img src="https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fwebsite%2Fpackage.json&query=%24.dependencies.astro&label=Astro&logo=astro&logoColor=white&color=BC52EE" alt="Astro"></a>
  <a href="https://github.com/Murmli/MurmliV2/blob/main/src/admin/package.json"><img src="https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fadmin%2Fpackage.json&query=%24.dependencies%5B%27%40angular%2Fcore%27%5D&label=Angular&logo=angular&logoColor=white&color=0F0F11" alt="Angular"></a>
</p>

**Murmli** soll Rezepte, Wochenplan, Einkaufsliste und Kalorienzähler in einer App für iOS und Android vereinen und dazu einen Assistenten bieten, dem man per Text, Sprache oder Foto sagt, was man braucht. Gedacht ist es für Einzelne und Haushalte, die gemeinsam planen und einkaufen.

## Aufbau

- [`src/app`](src/app): Flutter-App für iOS und Android ([docs/app.md](docs/app.md), [docs/apple.md](docs/apple.md), [docs/google-play.md](docs/google-play.md))
- [`src/widgetbook`](src/widgetbook): Widgetbook mit den Komponenten des UI-Baukastens und den Ansichten der Einkaufsliste, veröffentlicht auf [GitHub Pages](https://murmli.github.io/MurmliV2/) ([docs/app.md](docs/app.md#widgetbook))
- [`src/backend`](src/backend): ASP.NET Core API, Sync-Kern, Bereinigen der Einkaufsliste mit KI, Einstellungen, Kontostand und Abo-Stand zu Abo und Credits, EF Core mit PostgreSQL, Produktimport und Aspire-AppHost für lokal und Azure ([docs/api.md](docs/api.md), [docs/sync.md](docs/sync.md), [docs/ai.md](docs/ai.md), [docs/billing.md](docs/billing.md), [docs/database.md](docs/database.md), [docs/product-import.md](docs/product-import.md), [docs/telemetry.md](docs/telemetry.md), [docs/azure.md](docs/azure.md))
- [`src/auth`](src/auth): Anmeldedienst mit Better Auth auf Node.js, stellt die JWTs für die API aus ([docs/authentication.md](docs/authentication.md))
- [`src/website`](src/website): statische Astro-Website mit Einladungsseite ([docs/website.md](docs/website.md))
- [`src/admin`](src/admin): Admin-Bereich für die Verwaltung von Murmli, statische Angular-App mit Anmeldung über Apple und Google, zeigt und ändert die Einstellungen zu Abo und Credits, zeigt Verbrauch und Kosten der KI, pflegt die Preise dafür, legt für jede Aktion der KI das Modell fest, verwaltet die Schlüssel des KI-Anbieters, pausiert die KI für alle Konten, legt je Plattform die Mindestversion der App fest, zeigt Abo und Buchungen eines Kontos, korrigiert seine Credits, zeigt, wie viel es die KI nutzt, sperrt ihm die KI oder das ganze Konto, vergibt und entzieht den Zugang und zeigt alle Änderungen in einem Protokoll ([docs/admin.md](docs/admin.md))
- [`src/sync-cases`](src/sync-cases): JSON-Fälle und Kataloge des Sync-Vertrags für die Tests von Backend und App ([docs/sync.md](docs/sync.md))

Hintergrund und Entscheidungen stehen unter [docs/](docs), die Konventionen des Projekts in [AGENTS.md](AGENTS.md) und den dort verlinkten Bereichsregeln.

## Mitwirkende

<a href="https://github.com/Murmli/MurmliV2/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=Murmli/MurmliV2" alt="Mitwirkende">
</a>
