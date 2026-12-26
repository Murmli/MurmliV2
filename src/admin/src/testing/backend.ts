import { provideHttpClientTesting } from "@angular/common/http/testing";
import type { EnvironmentProviders, Provider } from "@angular/core";
import { appConfig } from "../app/app.config";
import { CONFIGURATION, type Configuration } from "../app/configuration";

export const apiOrigin = "https://api.example.com";
export const authOrigin = "https://id.example.com";
export const tokenUrl = `${authOrigin}/api/auth/token`;
export const signOutUrl = `${authOrigin}/api/auth/sign-out`;
export const accountUrl = `${apiOrigin}/v1/users/me`;
export const accessUrl = `${apiOrigin}/v1/admin/access`;

export function provideBackend({
	testUserSignIn = false,
} = {}): (Provider | EnvironmentProviders)[] {
	return [
		...appConfig.providers,
		provideHttpClientTesting(),
		{
			provide: CONFIGURATION,
			useValue: {
				apiOrigin,
				authOrigin,
				appleServicesId: "de.example.admin",
				googleWebClientId: "example.apps.googleusercontent.com",
				testUserSignIn,
			} satisfies Configuration,
		},
	];
}

let tokenCount = 0;

/** Valid for 15 minutes, issued by a clock that is years behind the one of the device. */
export function createAccessToken(subject = "subject-1"): string {
	tokenCount += 1;
	const issuedAt = 1_000_000 + tokenCount;
	return `header.${btoa(
		JSON.stringify({ sub: subject, iat: issuedAt, exp: issuedAt + 15 * 60 }),
	)}.signature`;
}
