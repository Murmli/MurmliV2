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
- Ein Ordner je Feature direkt unter `src/app`, jede Komponente darin in einem
  eigenen Ordner mit ihrem Namen, etwa
  `settings/setting-item/setting-item.ts`. Dort liegen nur Code, Template und
  Tests der Komponente, alles andere eines Features (Stores, auch die einer
  Komponente, Services, Interceptors, Typen, Funktionen, Direktiven) als
  einzelne Datei direkt im Ordner des Features. Nie Ordner nach Art des Codes
  (`components`, `services`, `models`), keine `index.ts` als Barrel.
- Standalone Components, keine NgModules. `standalone: true` nie schreiben, es
  ist der Standard.
- `changeDetection` nie setzen: `OnPush` ist seit Angular 22 der Standard.
- Signals bevorzugen (`signal`, `computed`, `input()`, `output()`).
- Host-Bindungen und -Listener im `host`-Objekt des Decorators, nie per
  `@HostBinding` oder `@HostListener`.
- `inject()` statt Konstruktor-Parameter.
- `@Service()` statt `@Injectable({ providedIn: 'root' })`. `@Injectable` nur,
  wo `@Service()` nicht reicht (etwa `useClass` oder ein anderer Scope als
  `root`). Beides gilt nicht für Stores.
- Zustand, den mehrere Komponenten teilen oder der Aufrufe der API steuert, in
  einem `signalStore` aus `@ngrx/signals`, Ausnahmen nennen die Bereichsregeln.
  Zustand von Formular, Dialog, Fokus und Ansicht bleibt als `signal` in der
  Komponente, auch das Modell von `form()`. Kein Store je Editor.
- Stores ohne `providedIn` in den `providers` der Komponente,
  `{ providedIn: 'root' }` nur für Zustand der ganzen App.
- Zustand eines Stores nur in dessen Methoden ändern, mit `patchState`, den
  Wert einer `httpResource` mit deren `set` oder `update`.
  `protectedState: false` nie.
- `httpResource` eines Stores privat (`_`) in `withProps`, nach außen nur per
  `asReadonly()` oder als abgeleitete Werte, nie in `withState` kopieren.
  Änderungen als `async`-Methode, ihr Ausgang ist der Rückgabewert, kein
  `rxMethod` dafür.
- `_` schützt nur beim Kompilieren: Geheimnisse und Tokens nie in `withState`
  oder `withProps`.
- `signalStoreFeature` erst ab zwei Stores, die es brauchen.
  `@ngrx/signals/resource` nicht nutzen, solange es experimentell ist.
- Stores über die Seite testen, die sie nutzt.
- `httpResource` nur zum Lesen, Änderungen über `HttpClient`. `value()` einer
  Resource erst nach `hasValue()` lesen, im Fehlerzustand wirft es.
- Dialoge, Menüs, Popover und andere Overlays mit `@angular/cdk` bauen, nie
  selbst und nie mit dem nativen `<dialog>`. Was der Browser oder Angular schon
  gut kann (native Eingaben, Tabellen, `<details>`), bleibt nativ.
- Native Control Flow (`@if`, `@for`, `@switch`), nie `*ngIf`, `*ngFor` oder
  `*ngSwitch`.
- Formulare nur mit Signal Forms (`@angular/forms/signals`), keine
  Template-driven oder Reactive Forms. Vor der Arbeit damit immer die aktuelle
  Doku lesen (`search_documentation` des MCP-Servers `angular-cli`, sonst
  context7 bzw. angular.dev).
- Kein `ngSubmit`/`submit` auf dem `form`-Tag: Submit läuft über die
  `formRoot`-Directive und die Option `submission` von `form()`.
