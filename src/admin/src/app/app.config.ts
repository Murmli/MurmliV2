import { registerLocaleData } from "@angular/common";
import { provideHttpClient, withInterceptors } from "@angular/common/http";
import localeDe from "@angular/common/locales/de";
import {
	type ApplicationConfig,
	LOCALE_ID,
	provideBrowserGlobalErrorListeners,
} from "@angular/core";
import { provideRouter, TitleStrategy } from "@angular/router";
import { routes } from "./app.routes";
import { accessTokenInterceptor } from "./session/access-token-interceptor";
import { adminAccessInterceptor } from "./session/admin-access-interceptor";
import { SessionTitle } from "./session/session-title";

registerLocaleData(localeDe);

export const appConfig: ApplicationConfig = {
	providers: [
		{ provide: LOCALE_ID, useValue: "de" },
		provideBrowserGlobalErrorListeners(),
		provideHttpClient(
			withInterceptors([adminAccessInterceptor, accessTokenInterceptor]),
		),
		provideRouter(routes),
		{ provide: TitleStrategy, useExisting: SessionTitle },
	],
};
