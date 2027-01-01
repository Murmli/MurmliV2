import { registerLocaleData } from "@angular/common";
import { provideHttpClient, withInterceptors } from "@angular/common/http";
import localeDe from "@angular/common/locales/de";
import {
	type ApplicationConfig,
	LOCALE_ID,
	provideBrowserGlobalErrorListeners,
} from "@angular/core";
import {
	provideRouter,
	RouteReuseStrategy,
	TitleStrategy,
	withComponentInputBinding,
	withInMemoryScrolling,
	withRouterConfig,
} from "@angular/router";
import { provideHlmSidebarConfig } from "@spartan-ng/helm/sidebar";
import { routes } from "./app.routes";
import { accessTokenInterceptor } from "./session/access-token-interceptor";
import { adminAccessInterceptor } from "./session/admin-access-interceptor";
import { SessionTitle } from "./session/session-title";
import { PageReuse } from "./shared/page-reuse";

registerLocaleData(localeDe);

export const appConfig: ApplicationConfig = {
	providers: [
		{ provide: LOCALE_ID, useValue: "de" },
		provideBrowserGlobalErrorListeners(),
		provideHttpClient(
			withInterceptors([adminAccessInterceptor, accessTokenInterceptor]),
		),
		provideRouter(
			routes,
			withComponentInputBinding(),
			withInMemoryScrolling({ scrollPositionRestoration: "enabled" }),
			// The default overwrites the entry of the history that a person has refused to go back to
			withRouterConfig({ canceledNavigationResolution: "computed" }),
		),
		provideHlmSidebarConfig({
			closeMobileSidebarOnMenuButtonClick: true,
			// The copy writes a cookie, which this deletes at once
			sidebarCookieMaxAge: 0,
			// Without a key there is no shortcut, it would open the navigation above a confirmation
			sidebarKeyboardShortcut: "",
		}),
		{ provide: RouteReuseStrategy, useExisting: PageReuse },
		{ provide: TitleStrategy, useExisting: SessionTitle },
	],
};
