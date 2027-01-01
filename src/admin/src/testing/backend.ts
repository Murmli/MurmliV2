import {
	HttpTestingController,
	provideHttpClientTesting,
} from "@angular/common/http/testing";
import type { EnvironmentProviders, Provider } from "@angular/core";
import { TestBed } from "@angular/core/testing";
import { appConfig } from "../app/app.config";
import { CONFIGURATION, type Configuration } from "../app/configuration";
import { AdminAccess } from "../app/session/admin-access";
import { Session } from "../app/session/session";
import { settle } from "./page";

export const apiOrigin = "https://api.example.com";
export const authOrigin = "https://id.example.com";
export const tokenUrl = `${authOrigin}/api/auth/token`;
export const signOutUrl = `${authOrigin}/api/auth/sign-out`;
export const accountUrl = `${apiOrigin}/v1/users/me`;
export const accessUrl = `${apiOrigin}/v1/admin/access`;
export const ownAccountId = "3f1c0f5e-0000-4000-8000-0000000000ff";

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

/** As `ownAccountId` with access to the admin area. Needs fake timers. */
export async function signIn(): Promise<HttpTestingController> {
	TestBed.configureTestingModule({ providers: provideBackend() });
	const backend = TestBed.inject(HttpTestingController);
	TestBed.inject(AdminAccess);
	void TestBed.inject(Session).restore();
	backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
	await settle();
	backend.expectOne(accountUrl).flush({ id: ownAccountId });
	await settle();
	backend
		.expectOne(accessUrl)
		.flush(null, { status: 204, statusText: "No Content" });
	return backend;
}
