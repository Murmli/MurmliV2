import { HttpClient } from "@angular/common/http";
import { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { firstValueFrom } from "rxjs";
import {
	accountUrl,
	apiOrigin,
	authOrigin,
	createAccessToken,
	provideBackend,
	signOutUrl,
	tokenUrl,
} from "../../testing/backend";
import { Session } from "./session";

describe("Session", () => {
	const minute = 60 * 1000;
	const settingsUrl = `${apiOrigin}/v1/settings`;
	const usageUrl = `${apiOrigin}/v1/usage`;
	let session: Session;
	let backend: HttpTestingController;

	beforeEach(() => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		session = TestBed.inject(Session);
		backend = TestBed.inject(HttpTestingController);
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const settle = () => vi.advanceTimersByTimeAsync(0);

	async function answerToken(token = createAccessToken()): Promise<string> {
		backend.expectOne(tokenUrl).flush({ token });
		await settle();
		return token;
	}

	async function answerAccount(id = "account-1"): Promise<void> {
		backend.expectOne(accountUrl).flush({ id });
		await settle();
	}

	async function signIn(): Promise<string> {
		void session.restore();
		const token = await answerToken();
		await answerAccount();
		return token;
	}

	function get(url: string): Promise<string> {
		return firstValueFrom(TestBed.inject(HttpClient).get(url)).then(
			() => "answered",
			(error) => `failed with ${error.status}`,
		);
	}

	function expectAuthorization(url: string, token: string) {
		const call = backend.expectOne(url);
		expect(call.request.headers.get("Authorization")).toBe(`Bearer ${token}`);
		return call;
	}

	it("restore with a kept session signs in with the account id of the API", async () => {
		void session.restore();
		const tokenCall = backend.expectOne(tokenUrl);
		const token = createAccessToken();

		expect(session.state()).toEqual({ status: "restoring" });
		expect(tokenCall.request.credentials).toBe("include");

		tokenCall.flush({ token });
		await settle();
		expectAuthorization(accountUrl, token).flush({ id: "account-1" });
		await settle();

		expect(session.state()).toEqual({
			status: "signed-in",
			accountId: "account-1",
		});
	});

	it("restore without a session signs out", async () => {
		void session.restore();
		backend
			.expectOne(tokenUrl)
			.flush(null, { status: 401, statusText: "Unauthorized" });
		await settle();

		expect(session.state()).toEqual({ status: "signed-out" });
	});

	it("restore during an outage of the auth service is unavailable until a retry succeeds", async () => {
		void session.restore();
		backend.expectOne(tokenUrl).error(new ProgressEvent("error"));
		await settle();

		expect(session.state()).toEqual({ status: "unavailable" });

		await signIn();

		expect(session.state().status).toBe("signed-in");
	});

	it("restore during an outage of the API is unavailable", async () => {
		void session.restore();
		await answerToken();
		backend
			.expectOne(accountUrl)
			.flush(null, { status: 503, statusText: "Service Unavailable" });
		await settle();

		expect(session.state()).toEqual({ status: "unavailable" });
	});

	it("parallel requests a minute before the token expires share one renewal", async () => {
		const token = await signIn();
		await vi.advanceTimersByTimeAsync(14 * minute - 1);
		void get(settingsUrl);
		await settle();
		expectAuthorization(settingsUrl, token).flush({});
		await vi.advanceTimersByTimeAsync(1);

		void get(settingsUrl);
		void get(usageUrl);
		await settle();
		const renewed = await answerToken();

		expectAuthorization(settingsUrl, renewed);
		expectAuthorization(usageUrl, renewed);
	});

	it("parallel requests rejected by the API are repeated after one renewal", async () => {
		await signIn();
		const outcomes = [get(settingsUrl), get(usageUrl)];
		await settle();
		const settings = backend.expectOne(settingsUrl);
		const usage = backend.expectOne(usageUrl);

		settings.flush(null, { status: 401, statusText: "Unauthorized" });
		await settle();
		const renewed = await answerToken();
		usage.flush(null, { status: 401, statusText: "Unauthorized" });
		await settle();
		expectAuthorization(settingsUrl, renewed).flush({});
		expectAuthorization(usageUrl, renewed).flush({});

		expect(await Promise.all(outcomes)).toEqual(["answered", "answered"]);
	});

	it("a request rejected again after the renewal fails and stays signed in", async () => {
		await signIn();
		const outcome = get(settingsUrl);
		await settle();
		backend
			.expectOne(settingsUrl)
			.flush(null, { status: 401, statusText: "Unauthorized" });
		await settle();
		await answerToken();
		backend
			.expectOne(settingsUrl)
			.flush(null, { status: 401, statusText: "Unauthorized" });

		expect(await outcome).toBe("failed with 401");
		expect(session.state().status).toBe("signed-in");
	});

	it("a renewal rejected by the auth service signs out", async () => {
		await signIn();
		await vi.advanceTimersByTimeAsync(14 * minute);
		const outcome = get(settingsUrl);
		await settle();
		backend
			.expectOne(tokenUrl)
			.flush(null, { status: 401, statusText: "Unauthorized" });

		expect(await outcome).toBe("failed with 401");
		expect(session.state()).toEqual({ status: "signed-out" });
	});

	it("a renewal during an outage fails the request, stays signed in and is tried again", async () => {
		await signIn();
		await vi.advanceTimersByTimeAsync(14 * minute);
		const outcome = get(settingsUrl);
		await settle();
		backend
			.expectOne(tokenUrl)
			.flush(null, { status: 503, statusText: "Service Unavailable" });

		expect(await outcome).toBe("failed with 503");
		expect(session.state().status).toBe("signed-in");

		void get(settingsUrl);
		await settle();
		expectAuthorization(settingsUrl, await answerToken());
	});

	it("a renewal for another account starts over and fails the request of the old one", async () => {
		await signIn();
		await vi.advanceTimersByTimeAsync(14 * minute);
		const outcome = get(settingsUrl);
		await settle();
		await answerToken(createAccessToken("subject-2"));

		expect(session.state()).toEqual({ status: "restoring" });
		expect(await outcome).toBe("failed with undefined");

		await answerToken(createAccessToken("subject-2"));
		await answerAccount("account-2");

		expect(session.state()).toEqual({
			status: "signed-in",
			accountId: "account-2",
		});
	});

	it("signOut waits for a running renewal and signs out", async () => {
		await signIn();
		await vi.advanceTimersByTimeAsync(14 * minute);
		void get(settingsUrl);
		await settle();
		void session.signOut();
		await settle();
		backend.expectNone(signOutUrl);

		await answerToken();
		backend.expectOne(settingsUrl);
		const signOut = backend.expectOne(signOutUrl);
		expect(signOut.request.credentials).toBe("include");
		signOut.flush(null);
		await settle();

		expect(session.state()).toEqual({ status: "signed-out" });
	});

	it("a failed signOut stays signed in", async () => {
		const token = await signIn();
		const signOut = session.signOut();
		await settle();
		backend
			.expectOne(signOutUrl)
			.flush(null, { status: 500, statusText: "Internal Server Error" });

		await expect(signOut).rejects.toThrow();
		expect(session.state().status).toBe("signed-in");

		void get(settingsUrl);
		await settle();
		expectAuthorization(settingsUrl, token);
	});

	it("a renewal answered after signOut stays signed out and sends no request", async () => {
		await signIn();
		await vi.advanceTimersByTimeAsync(14 * minute);
		void session.signOut();
		await settle();
		void get(settingsUrl);
		await settle();
		backend.expectOne(signOutUrl).flush(null);
		await settle();
		await answerToken();

		expect(session.state()).toEqual({ status: "signed-out" });
		backend.expectNone(settingsUrl);
	});

	it.each([
		`${authOrigin}/api/auth/token`,
		"https://foreign.example.com/v1/settings",
		`${apiOrigin}.example.org/v1/settings`,
	])("a request to %s gets no access token", async (url) => {
		await signIn();
		void get(url);
		await settle();

		expect(backend.expectOne(url).request.headers.has("Authorization")).toBe(
			false,
		);
	});
});
