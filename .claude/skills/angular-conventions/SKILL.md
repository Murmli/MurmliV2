---
name: angular-conventions
description: Bei Angular-Entwicklung nutzen – Komponenten, Signals, Services, HTTP, Formulare. Enthält die Angular-Konventionen dieses Projekts.
---

# Angular-Konventionen

Regeln, die nur für eine App gelten, stehen in deren Bereichsregeln und gehen
vor.

- Vor Änderungen am Code die Best Practices des MCP-Servers `angular-cli`
  laden, falls er verfügbar ist (`list_projects`, dann `get_best_practices`
  mit dem Pfad des Workspace). Widersprechen sie diesen Konventionen oder den
  Bereichsregeln, gelten sie dort nicht.
- Standalone Components, keine NgModules. `standalone: true` nie schreiben, es
  ist der Standard.
- `changeDetection` nie setzen: `OnPush` ist seit Angular 22 der Standard.
- Signals bevorzugen (`signal`, `computed`, `input()`, `output()`).
- Host-Bindungen und -Listener im `host`-Objekt des Decorators, nie per
  `@HostBinding` oder `@HostListener`.
- `inject()` statt Konstruktor-Parameter.
- `@Service()` statt `@Injectable({ providedIn: 'root' })`. `@Injectable` nur,
  wo `@Service()` nicht reicht (etwa `useClass` oder ein anderer Scope als
  `root`).
- `httpResource` nur zum Lesen, Änderungen über `HttpClient`. `value()` einer
  Resource erst nach `hasValue()` lesen, im Fehlerzustand wirft es.
- Native Control Flow (`@if`, `@for`, `@switch`), nie `*ngIf`, `*ngFor` oder
  `*ngSwitch`.
- Formulare nur mit Signal Forms (`@angular/forms/signals`), keine
  Template-driven oder Reactive Forms. Vor der Arbeit damit immer die aktuelle
  Doku lesen (`search_documentation` des MCP-Servers `angular-cli`, sonst
  context7 bzw. angular.dev).
- Kein `ngSubmit`/`submit` auf dem `form`-Tag: Submit läuft über die
  `formRoot`-Directive und die Option `submission` von `form()`.
