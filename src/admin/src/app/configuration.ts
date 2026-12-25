import { InjectionToken } from "@angular/core";

declare global {
	const API_ORIGIN: string;
	const AUTH_ORIGIN: string;
	const APPLE_SERVICES_ID: string;
	const GOOGLE_WEB_CLIENT_ID: string;
	const TEST_USER_SIGN_IN: boolean;
}

export interface Configuration {
	readonly apiOrigin: string;
	readonly authOrigin: string;
	readonly appleServicesId: string;
	readonly googleWebClientId: string;
	readonly testUserSignIn: boolean;
}

export const CONFIGURATION = new InjectionToken<Configuration>(
	"CONFIGURATION",
	{
		factory: () => ({
			apiOrigin: API_ORIGIN,
			authOrigin: AUTH_ORIGIN,
			appleServicesId: APPLE_SERVICES_ID,
			googleWebClientId: GOOGLE_WEB_CLIENT_ID,
			testUserSignIn: TEST_USER_SIGN_IN,
		}),
	},
);
