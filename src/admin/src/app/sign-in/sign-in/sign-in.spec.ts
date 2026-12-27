import {
	HttpTestingController,
	type TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import {
	accountUrl,
	authOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../../testing/backend";
import { fill, settle } from "../../../testing/page";
import { Session } from "../../session/session";
import { SignIn } from "./sign-in";

describe("SignIn", () => {
	const socialUrl = `${authOrigin}/api/auth/sign-in/social`;
	const failed = "Die Anmeldung ist fehlgeschlagen. Bitte versuche es erneut.";
	const apple = { init: vi.fn(), signIn: vi.fn() };
	const google = { initialize: vi.fn(), renderButton: vi.fn() };
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(() => {
		// The spec files of a worker share one document, and others leave scripts there
		for (const script of document.head.querySelectorAll("script")) {
			script.remove();
		}
		vi.useFakeTimers();
		vi.stubGlobal("AppleID", { auth: apple });
		vi.stubGlobal("google", { accounts: { id: google } });
	});

	afterEach(() => {
		vi.resetAllMocks();
		vi.unstubAllGlobals();
		vi.useRealTimers();
		backend.verify();
	});

	const reject = (call: TestRequest) =>
		call.flush(null, { status: 401, statusText: "Unauthorized" });

	const findScripts = (host: string) =>
		document.head.querySelectorAll(`script[src^="https://${host}/"]`);

	async function finishScript(host: string, outcome: "load" | "error") {
		findScripts(host)[0].dispatchEvent(new Event(outcome));
		await settle();
	}

	async function show({ testUserSignIn = false } = {}): Promise<void> {
		TestBed.configureTestingModule({
			providers: provideBackend({ testUserSignIn }),
		});
		backend = TestBed.inject(HttpTestingController);
		void TestBed.inject(Session).restore();
		reject(backend.expectOne(tokenUrl));
		await settle();
		page = TestBed.createComponent(SignIn).nativeElement;
		await settle();
	}

	async function showWithProviders(): Promise<void> {
		await show();
		await finishScript("appleid.cdn-apple.com", "load");
		await finishScript("accounts.google.com", "load");
	}

	const findAppleButton = () =>
		page.querySelector("img[alt='Mit Apple anmelden']")?.closest("button");

	async function click(button: HTMLButtonElement | null | undefined) {
		button?.click();
		await settle();
	}

	async function chooseGoogleAccount(credential: string): Promise<void> {
		google.initialize.mock.lastCall?.[0].callback({ credential });
		await settle();
	}

	const readAlert = () =>
		page.querySelector("[role=alert]")?.textContent?.trim();

	it.each([
		"user_cancelled_authorize",
		"popup_closed_by_user",
		"user_trigger_new_signin_flow",
	])("stays silent when Apple reports the cancellation %s", async (error) => {
		await showWithProviders();
		apple.signIn.mockRejectedValue({ error });

		await click(findAppleButton());

		expect(apple.signIn).toHaveBeenCalledOnce();
		expect(readAlert()).toBeUndefined();
	});

	it("shows a failure when Apple reports any other error", async () => {
		await showWithProviders();
		apple.signIn.mockRejectedValue({ error: "invalid_client" });

		await click(findAppleButton());

		expect(readAlert()).toBe(failed);
	});

	it("explains how to allow the popup when the browser blocked it", async () => {
		await showWithProviders();
		apple.signIn.mockRejectedValue({ error: "popup_blocked_by_browser" });

		await click(findAppleButton());

		expect(readAlert()).toContain("Erlaube Pop-ups");
	});

	it("signs in with the identity token of Apple", async () => {
		await showWithProviders();
		apple.signIn.mockResolvedValue({
			authorization: { id_token: "apple-token" },
		});

		await click(findAppleButton());
		const call = backend.expectOne(socialUrl);
		expect(call.request.body).toEqual({
			provider: "apple",
			idToken: { token: "apple-token" },
		});
		expect(call.request.credentials).toBe("include");
		call.flush(null);
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
		backend.expectOne(accountUrl).flush({ id: "account-1" });
		await settle();

		expect(TestBed.inject(Session).state()).toEqual({
			status: "signed-in",
			accountId: "account-1",
		});
	});

	it("shows a failure when the auth service rejects the token of Google and allows a new attempt", async () => {
		await showWithProviders();

		await chooseGoogleAccount("google-token");
		const call = backend.expectOne(socialUrl);
		expect(call.request.body).toEqual({
			provider: "google",
			idToken: { token: "google-token" },
		});
		reject(call);
		await settle();

		expect(readAlert()).toBe(failed);

		await chooseGoogleAccount("google-token");
		backend.expectOne(socialUrl).flush(null);
		await settle();

		expect(TestBed.inject(Session).state()).toEqual({ status: "signed-out" });
		backend.expectOne(tokenUrl);
	});

	it("shows a failure when the browser does not keep the cookie", async () => {
		await showWithProviders();

		await chooseGoogleAccount("google-token");
		backend.expectOne(socialUrl).flush(null);
		await settle();
		reject(backend.expectOne(tokenUrl));
		await settle();

		expect(readAlert()).toBe(failed);
	});

	it("starts no second sign-in while one runs", async () => {
		await showWithProviders();
		await chooseGoogleAccount("google-token");

		await click(findAppleButton());
		await chooseGoogleAccount("other-google-token");

		expect(apple.signIn).not.toHaveBeenCalled();
		backend.expectOne(socialUrl);
	});

	it("initializes Google only once when it is shown again", async () => {
		await showWithProviders();
		TestBed.createComponent(SignIn);
		await settle();

		expect(google.initialize).toHaveBeenCalledOnce();
		expect(google.renderButton).toHaveBeenCalledTimes(2);
	});

	it.each([
		["appleid.cdn-apple.com", "Apple"],
		["accounts.google.com", "Google"],
	])("loads the script of %s again after a failure", async (host, provider) => {
		await show();
		await finishScript(host, "error");

		expect(readAlert()).toBe(
			`Die Anmeldung mit ${provider} konnte nicht geladen werden.`,
		);
		expect(findScripts(host)).toHaveLength(0);

		await click(page.querySelector<HTMLButtonElement>("button.button"));
		await finishScript(host, "load");

		expect(readAlert()).toBeUndefined();
	});

	it.each(["load", "error"] as const)(
		"says that the sign-in with Google is loading until the %s of its script",
		async (outcome) => {
			await show();
			const readProgress = () =>
				page.querySelector("[role=status]")?.textContent?.trim();

			expect(readProgress()).toBe("Die Anmeldung mit Google wird geladen.");

			await finishScript("accounts.google.com", outcome);

			expect(readProgress()).toBeUndefined();
		},
	);

	it("offers the form of the test user instead of Apple where it is enabled", async () => {
		await show({ testUserSignIn: true });

		expect(findAppleButton()).toBeUndefined();
		expect(findScripts("appleid.cdn-apple.com")).toHaveLength(0);

		for (const [type, value] of [
			["email", "test@example.com"],
			["password", "made-up"],
		]) {
			const input = page.querySelector<HTMLInputElement>(`input[type=${type}]`);
			if (input) {
				fill(input, value);
			}
		}
		await click(page.querySelector<HTMLButtonElement>("button[type=submit]"));

		expect(
			backend.expectOne(`${authOrigin}/api/auth/sign-in/email`).request.body,
		).toEqual({ email: "test@example.com", password: "made-up" });
	});

	it("offers no form where the test user is not enabled", async () => {
		await showWithProviders();

		expect(page.querySelector("form")).toBeNull();
		expect(findAppleButton()).toBeDefined();
	});
});
