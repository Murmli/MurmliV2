import { provideHttpClient, withInterceptors } from "@angular/common/http";
import {
	type ApplicationConfig,
	provideBrowserGlobalErrorListeners,
} from "@angular/core";
import { provideRouter, TitleStrategy } from "@angular/router";
import { routes } from "./app.routes";
import { accessTokenInterceptor } from "./session/access-token-interceptor";
import { adminAccessInterceptor } from "./session/admin-access-interceptor";
import { SessionTitle } from "./session/session-title";

export const appConfig: ApplicationConfig = {
	providers: [
		provideBrowserGlobalErrorListeners(),
		provideHttpClient(
			withInterceptors([adminAccessInterceptor, accessTokenInterceptor]),
		),
		provideRouter(routes),
		{ provide: TitleStrategy, useExisting: SessionTitle },
	],
};
