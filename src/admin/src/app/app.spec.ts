import { HttpClient } from "@angular/common/http";
import {
	HttpTestingController,
	type TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import {
	accessUrl,
	accountUrl,
	apiOrigin,
	createAccessToken,
	provideBackend,
	signOutUrl,
	tokenUrl,
} from "../testing/backend";
import {
	answer,
	click,
	fill,
	findButton,
	findDialog,
	findLink,
	loseAnswer,
	refuse,
	settle,
} from "../testing/page";
import { App } from "./app";
import type { Account } from "./credit-corrections/account";
import { Session } from "./session/session";
import type { SettingList } from "./settings/setting";

describe("App", () => {
	const adminUrl = `${apiOrigin}/v1/admin/settings`;
	const accountsUrl = `${apiOrigin}/v1/admin/accounts`;
	const account: Account = {
		accountId: "3f1c0f5e-0000-4000-8000-000000000001",
		displayName: "Erika Beispiel",
		createdAt: Date.parse("2026-02-28T23:30:00Z"),
		balance: 100,
		isPaidByOther: false,
		isRefundLocked: false,
	};
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		await load("/irgendwas/tief");
	});

	afterEach(() => {
		vi.useRealTimers();
	});

	async function load(address: string): Promise<void> {
		TestBed.resetTestingModule();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		await TestBed.inject(Router).navigateByUrl(address);
		page = TestBed.createComponent(App).nativeElement;
	}

	async function identify(number = 1): Promise<void> {
		backend
			.expectOne(tokenUrl)
			.flush({ token: createAccessToken(`subject-${number}`) });
		await settle();
		backend.expectOne(accountUrl).flush({ id: `account-${number}` });
		await settle();
	}

	async function grantAccess(): Promise<void> {
		backend
			.expectOne(accessUrl)
			.flush(null, { status: 204, statusText: "No Content" });
		await settle();
	}

	const refuseAccess = (call = backend.expectOne(accessUrl)) =>
		refuse(call, 403, "admin-access-missing");

	async function signIn(): Promise<void> {
		await identify();
		await grantAccess();
	}

	async function requestAdminData(): Promise<TestRequest> {
		TestBed.inject(HttpClient)
			.get(adminUrl)
			.subscribe({ error: () => undefined });
		await settle();
		return backend.expectOne(adminUrl);
	}

	function focusSignOut(): void {
		page.querySelector<HTMLButtonElement>("header button")?.focus();
	}

	async function follow(label: string): Promise<void> {
		findLink(label).focus();
		await click(label);
	}

	const findTerm = () =>
		page.querySelectorAll<HTMLInputElement>("form input")[0];

	async function searchAccount(): Promise<void> {
		fill(findTerm(), "Erika");
		await settle();
		await click("Suchen");
		await answer(backend.expectOne(`${accountsUrl}/search`), {
			accounts: [account],
			hasMore: false,
		});
	}

	it("offers a retry instead of the sign-in during an outage", async () => {
		await loseAnswer(backend.expectOne(tokenUrl));

		expect(page.querySelector("[role=alert]")?.textContent).toContain(
			"nicht erreichbar",
		);
		expect(page.querySelector("app-sign-in")).toBeNull();

		await click("Erneut versuchen");
		await signIn();

		expect(page.querySelector("header")?.textContent).toContain("account-1");
	});

	it("shows the requested page only after the sign-in", async () => {
		await refuse(backend.expectOne(tokenUrl), 401);

		expect(page.querySelector("app-sign-in")).not.toBeNull();
		expect(page.querySelector("router-outlet")).toBeNull();
		expect(document.title).toBe("Murmli Admin");
	});

	it("shows the requested page to a person who is signed in", async () => {
		await signIn();

		expect(page.querySelector("main h1")?.textContent).toBe(
			"Seite nicht gefunden",
		);
		expect(document.title).toBe("Seite nicht gefunden – Murmli Admin");
	});

	it("marks the current page in the navigation", async () => {
		await signIn();
		const navigation = page.querySelector("header nav");
		const readCurrent = () =>
			navigation?.querySelector("[aria-current=page]")?.textContent;

		expect(readCurrent()).toBeUndefined();

		await TestBed.inject(Router).navigateByUrl("/einstellungen");
		await settle();

		expect(readCurrent()).toBe("Einstellungen");
		expect(page.querySelector("main h1")?.textContent).toBe("Einstellungen");
		expect(document.title).toBe("Einstellungen – Murmli Admin");
	});

	it("says that the access is checked until the API answers", async () => {
		await identify();

		expect(page.querySelector("main [role=status]")?.textContent).toContain(
			"Dein Zugang wird geprüft",
		);
		expect(document.title).toBe("Murmli Admin");
	});

	it("shows an account without access its id instead of the page until the access is granted", async () => {
		await identify();
		await refuseAccess();

		expect(page.querySelector("main h1")?.textContent).toBe("Kein Zugang");
		expect(page.querySelector("main")?.textContent).toContain("account-1");
		expect(page.querySelector("header nav")).toBeNull();
		expect(document.title).toBe("Murmli Admin");

		await click("Erneut prüfen");
		await signIn();

		expect(page.querySelector("main h1")?.textContent).toBe(
			"Seite nicht gefunden",
		);
	});

	it.each([403, 503])(
		"offers a retry when the check of the access fails with a bare %i",
		async (status) => {
			await identify();
			await refuse(backend.expectOne(accessUrl), status);

			expect(page.querySelector("main [role=alert]")?.textContent).toBe(
				"Dein Zugang konnte nicht geprüft werden.",
			);
			expect(page.querySelector("app-no-access")).toBeNull();

			await click("Erneut versuchen");
			await signIn();

			expect(page.querySelector("router-outlet")).not.toBeNull();
		},
	);

	it("replaces the page when any later admin request finds the access revoked", async () => {
		await signIn();
		await refuseAccess(await requestAdminData());

		expect(page.querySelector("app-no-access")).not.toBeNull();
		expect(page.querySelector("router-outlet")).toBeNull();
	});

	it("checks the access of another account anew and ignores a late answer for the previous one", async () => {
		await signIn();
		const late = await requestAdminData();
		await vi.advanceTimersByTimeAsync(14 * 60 * 1000);
		TestBed.inject(HttpClient)
			.get(adminUrl)
			.subscribe({ error: () => undefined });
		await settle();
		backend
			.expectOne(tokenUrl)
			.flush({ token: createAccessToken("subject-2") });
		await settle();
		await identify(2);

		expect(page.querySelector("router-outlet")).toBeNull();

		await grantAccess();
		await refuseAccess(late);

		expect(page.querySelector("header")?.textContent).toContain("account-2");
		expect(page.querySelector("router-outlet")).not.toBeNull();
	});

	it("checks the access anew after a sign-out", async () => {
		await identify();
		await refuseAccess();
		await click("Abmelden");
		backend.expectOne(signOutUrl).flush(null);
		await settle();

		expect(page.querySelector("app-no-access")).toBeNull();

		void TestBed.inject(Session).restore();
		await signIn();

		expect(page.querySelector("router-outlet")).not.toBeNull();
	});

	it("moves the focus to the sign-in when the person signs out while the access is checked", async () => {
		await identify();
		focusSignOut();
		await click("Abmelden");
		backend.expectOne(signOutUrl).flush(null);
		await settle();

		expect(document.activeElement).toBe(page.querySelector("main"));
	});

	it("leaves the focus in the header when the check of the access ends", async () => {
		await refuse(backend.expectOne(tokenUrl), 401);
		void TestBed.inject(Session).restore();
		await identify();
		focusSignOut();
		await grantAccess();

		expect(page.querySelector("router-outlet")).not.toBeNull();
		expect(document.activeElement).toBe(page.querySelector("header button"));
	});

	it("opens the account of the address after a reload and moves the focus only once it is lost", async () => {
		await load(`/credits/${account.accountId}`);
		await signIn();
		const call = backend.expectOne(`${accountsUrl}/credits`);

		expect(call.request.body).toEqual({ accountId: account.accountId });
		expect(document.activeElement).toBe(document.body);

		await refuse(call, 503);

		expect(document.activeElement).toBe(document.body);

		findButton("Erneut versuchen").focus();
		await click("Erneut versuchen");

		expect(document.activeElement?.textContent).toBe("Gewähltes Konto");
	});

	it("shows neither term nor hits to the next person who signs in", async () => {
		await signIn();
		await follow("Credits");
		await searchAccount();
		await click("Abmelden");
		await answer(backend.expectOne(signOutUrl), null);
		void TestBed.inject(Session).restore();
		await identify(2);
		await grantAccess();

		expect(findTerm().value).toBe("");
		expect(page.querySelector("app-account-summary")).toBeNull();
		backend.expectNone(`${accountsUrl}/search`);
	});

	it("moves the focus to the page when a navigation removes the element that had it", async () => {
		await signIn();

		expect(document.activeElement).toBe(document.body);

		await follow("Zur Startseite");

		expect(page.querySelector("main h1")?.textContent).toBe("Admin-Bereich");
		expect(document.activeElement).toBe(page.querySelector("main"));
	});

	it("leaves the focus where the page of an account puts it", async () => {
		await signIn();
		await follow("Credits");
		await searchAccount();
		await follow(`Auswählen: Erika Beispiel, ${account.accountId}`);

		expect(document.activeElement?.textContent).toBe("Gewähltes Konto");

		await follow("Anderes Konto wählen");

		expect(document.activeElement).toBe(page.querySelector("main"));
	});

	it("leaves the focus in the navigation", async () => {
		await signIn();
		await follow("Einstellungen");

		expect(page.querySelector("main h1")?.textContent).toBe("Einstellungen");
		expect(document.activeElement).toBe(findLink("Einstellungen"));
	});

	it("closes an open confirmation without sending anything when the session ends", async () => {
		await signIn();
		await TestBed.inject(Router).navigateByUrl("/einstellungen");
		await settle();
		backend.expectOne(adminUrl).flush({
			appliesWithinSeconds: 90,
			settings: [
				{
					name: "StartingCredits",
					kind: "integer",
					minimum: "3",
					maximum: "4000",
					value: "1234",
					storedValue: "12a",
					isValid: false,
				},
			],
		} satisfies SettingList);
		await settle();
		await click("Ändern: Startguthaben");
		await click("Speichern");

		expect(findDialog()).not.toBeNull();

		await refuse(await requestAdminData(), 401);
		await refuse(backend.expectOne(tokenUrl), 401);

		expect(page.querySelector("app-sign-in")).not.toBeNull();
		expect(findDialog()).toBeNull();
		expect(page.hasAttribute("aria-hidden")).toBe(false);
		backend.verify();
	});

	it("stays signed in and says so when the sign-out fails", async () => {
		await signIn();
		await click("Abmelden");
		await refuse(backend.expectOne(signOutUrl), 500);

		expect(page.querySelector("header")?.textContent).toContain("account-1");
		expect(page.querySelector("[role=alert]")?.textContent).toContain(
			"Das Abmelden ist fehlgeschlagen",
		);
	});
});
