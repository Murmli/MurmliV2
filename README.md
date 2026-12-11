<div align="center">

<img src="src/app/assets/icons/murmli_logo_1024.png" alt="App-Icon von Murmli" width="120">

# Murmli

Auf dem Weg zum Alltagsbegleiter rund ums Essen

[![CI](https://github.com/Murmli/MurmliV2/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Murmli/MurmliV2/actions/workflows/ci.yml?query=branch%3Amain)
[![Deployment Dev](https://img.shields.io/github/deployments/Murmli/MurmliV2/development?label=Deployment%20Dev&logo=githubactions&logoColor=white)](https://dev.murmli.de)
[![Widgetbook](https://img.shields.io/website?url=https%3A%2F%2Fmurmli.github.io%2FMurmliV2%2F&label=Widgetbook&logo=flutter&logoColor=white&up_message=online&down_message=offline)](https://murmli.github.io/MurmliV2/)

[![Flutter](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fapp%2F.fvmrc&query=%24.flutter&label=Flutter&logo=flutter&logoColor=white&color=02569B)](https://github.com/Murmli/MurmliV2/blob/main/src/app/.fvmrc)
[![.NET](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fbackend%2Fglobal.json&query=%24.sdk.version&label=.NET&logo=dotnet&logoColor=white&color=512BD4)](https://github.com/Murmli/MurmliV2/blob/main/src/backend/global.json)
[![Aspire](https://img.shields.io/badge/dynamic/xml?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fbackend%2FMurmli.Backend.Aspire%2FMurmli.Backend.Aspire.csproj&query=substring-after%28%2FProject%2F%40Sdk%2C%27%2F%27%29&label=Aspire&logo=dotnet&logoColor=white&color=512BD4)](https://github.com/Murmli/MurmliV2/blob/main/src/backend/Murmli.Backend.Aspire/Murmli.Backend.Aspire.csproj)
[![Node.js](https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fauth%2F.nvmrc&query=%24&label=Node.js&logo=nodedotjs&logoColor=white&color=5FA04E)](https://github.com/Murmli/MurmliV2/blob/main/src/auth/.nvmrc)
[![Astro](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FMurmli%2FMurmliV2%2Fmain%2Fsrc%2Fwebsite%2Fpackage.json&query=%24.dependencies.astro&label=Astro&logo=astro&logoColor=white&color=BC52EE)](https://github.com/Murmli/MurmliV2/blob/main/src/website/package.json)

</div>

Murmli soll Rezepte, Wochenplan, Einkaufsliste und Kalorienzähler in einer App für iOS und Android vereinen und dazu einen Assistenten bieten, dem man per Text, Sprache oder Foto sagt, was man braucht. Gedacht ist es für Einzelne und Haushalte, die gemeinsam planen und einkaufen.

## Stand

Murmli V2 ist der Neubau von [Version 1](https://www.murmli.de) und steckt noch im Test.

- **Gebaut** ist bisher vor allem die Einkaufsliste, die auch ohne Netz funktioniert und sich über die eigenen Geräte abgleicht, samt Backend, Anmeldung mit Apple bzw. Google und Produktdatenbank aus Open Food Facts.
- **Im Backend** steht das Teilen von Listen mit anderen Konten, in der App fehlt es noch ([#144](https://github.com/Murmli/MurmliV2/issues/144)).
- **Geplant** sind Rezepte, Wochenplan, Kalorienzähler und Assistent.

## Aufbau

- [`src/app`](src/app): Flutter-App für iOS und Android ([docs/app.md](docs/app.md), [docs/apple.md](docs/apple.md), [docs/google-play.md](docs/google-play.md))
- [`src/widgetbook`](src/widgetbook): Widgetbook mit den Komponenten des UI-Baukastens und den Ansichten der Einkaufsliste, veröffentlicht auf [GitHub Pages](https://murmli.github.io/MurmliV2/) ([docs/app.md](docs/app.md#widgetbook))
- [`src/backend`](src/backend): ASP.NET Core API, Sync-Kern, EF Core mit PostgreSQL, Produktimport und Aspire-AppHost für lokal und Azure ([docs/api.md](docs/api.md), [docs/sync.md](docs/sync.md), [docs/database.md](docs/database.md), [docs/product-import.md](docs/product-import.md), [docs/telemetry.md](docs/telemetry.md), [docs/azure.md](docs/azure.md))
- [`src/auth`](src/auth): Anmeldedienst mit Better Auth auf Node.js, stellt die JWTs für die API aus ([docs/authentication.md](docs/authentication.md))
- [`src/website`](src/website): statische Astro-Website mit Einladungsseite ([docs/website.md](docs/website.md))
- [`src/sync-cases`](src/sync-cases): JSON-Fälle und Kataloge des Sync-Vertrags für die Tests von Backend und App ([docs/sync.md](docs/sync.md))

Hintergrund und Entscheidungen stehen unter [docs/](docs), die Konventionen des Projekts in [AGENTS.md](AGENTS.md).

## Mitwirkende

<a href="https://github.com/Murmli/MurmliV2/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=Murmli/MurmliV2" alt="Mitwirkende">
</a>
