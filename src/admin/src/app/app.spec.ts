import { Location } from "@angular/common";
import { HttpClient } from "@angular/common/http";
import {
	HttpTestingController,
	type TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { account, accountsUrl, credits } from "../testing/account";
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
	findInputs,
	findLink,
	loseAnswer,
	readAlerts,
	readText,
	readTexts,
	refuse,
	settle,
} from "../testing/page";
import type { AiPauseDetails } from "./ai-pause/ai-pause-details";
import { App } from "./app";
import { Session } from "./session/session";
import type { SettingList } from "./settings/setting";

describe("App", () => {
	const adminUrl = `${apiOrigin}/v1/admin/settings`;
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		await load("/irgendwas/tief");
	});

	afterEach(() => {
		vi.unstubAllGlobals();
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

	const findNavigation = () =>
		document.querySelector("nav[aria-label=Hauptnavigation]");

	const readProgress = () =>
		Array.from(page.querySelectorAll("app-progress-message"), readText);

	async function readAccountMenu(): Promise<string | undefined> {
		await click("Konto");
		return document.querySelector("[role=menu]")?.textContent;
	}

	async function signOut(): Promise<void> {
		await click("Konto");
		await click("Abmelden");
	}

	async function copyAccountId(): Promise<void> {
		await click("Konto");
		await click("Konto-ID kopieren");
	}

	const usePhone = () =>
		vi.stubGlobal("matchMedia", () => ({
			matches: true,
			addEventListener: () => undefined,
			removeEventListener: () => undefined,
		}));

	async function follow(label: string): Promise<void> {
		findLink(label).focus();
		await click(label);
	}

	const findTerm = () => findInputs()[0];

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

		expect(await readAccountMenu()).toContain("account-1");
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
		const readCurrent = () =>
			findNavigation()
				?.querySelector("[aria-current=page]")
				?.textContent?.trim();

		expect(findNavigation()).not.toBeNull();
		expect(readCurrent()).toBeUndefined();

		await TestBed.inject(Router).navigateByUrl("/technik");
		await settle();

		expect(readCurrent()).toBe("Technik");
		expect(page.querySelector("main h1")?.textContent).toBe("Technik");
		expect(document.title).toBe("Technik – Murmli Admin");
	});

	it("says that the access is checked until the API answers", async () => {
		await identify();

		expect(page.querySelector("main [role=status]")?.textContent).toContain(
			"Dein Zugang wird geprüft",
		);
		expect(findNavigation()?.querySelector("[href='/technik']")).toBeNull();
		expect(document.title).toBe("Murmli Admin");
	});

	it("shows an account without access its id instead of the page until the access is granted", async () => {
		await identify();
		await refuseAccess();

		expect(page.querySelector("main h1")?.textContent).toBe("Kein Zugang");
		expect(page.querySelector("main")?.textContent).toContain("account-1");
		expect(findNavigation()).toBeNull();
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

		expect(await readAccountMenu()).toContain("account-2");
		expect(page.querySelector("router-outlet")).not.toBeNull();
	});

	it("checks the access anew after a sign-out", async () => {
		await identify();
		await refuseAccess();
		await signOut();
		backend.expectOne(signOutUrl).flush(null);
		await settle();

		expect(page.querySelector("app-no-access")).toBeNull();

		void TestBed.inject(Session).restore();
		await signIn();

		expect(page.querySelector("router-outlet")).not.toBeNull();
	});

	it("moves the focus to the sign-in when the person signs out while the access is checked", async () => {
		await identify();
		await signOut();
		backend.expectOne(signOutUrl).flush(null);
		await settle();

		expect(document.activeElement).toBe(page.querySelector("main"));
	});

	it("leaves the focus in the header when the check of the access ends", async () => {
		await refuse(backend.expectOne(tokenUrl), 401);
		void TestBed.inject(Session).restore();
		await identify();
		findButton("Konto").focus();
		await grantAccess();

		expect(page.querySelector("router-outlet")).not.toBeNull();
		expect(document.activeElement).toBe(findButton("Konto"));
	});

	it("opens the account of the address after a reload and moves the focus only once it is lost", async () => {
		await load(`/user/${account.accountId}`);
		await signIn();
		const call = backend.expectOne(`${accountsUrl}/search`);

		expect(call.request.body).toEqual({ term: account.accountId });
		expect(document.activeElement).toBe(document.body);

		await refuse(call, 503);

		expect(document.activeElement).toBe(document.body);

		findButton("Erneut versuchen").focus();
		await click("Erneut versuchen");

		expect(document.activeElement?.textContent).toBe("Gewähltes Konto");
	});

	it("shows neither term nor hits to the next person who signs in", async () => {
		await signIn();
		await follow("User");
		await searchAccount();
		await signOut();
		await answer(backend.expectOne(signOutUrl), null);
		void TestBed.inject(Session).restore();
		await identify(2);
		await grantAccess();

		expect(findTerm().value).toBe("");
		expect(page.textContent).not.toContain(account.accountId);
		backend.expectNone(`${accountsUrl}/search`);
	});

	it("leaves the address of the credits after the sign-out, when their page can no longer be asked", async () => {
		await load(`/user/${account.accountId}/credits`);
		await signIn();
		await answer(backend.expectOne(`${accountsUrl}/search`), {
			accounts: [account],
			hasMore: false,
		});
		await answer(backend.expectOne(`${accountsUrl}/credit-bookings`), credits);
		await signOut();
		await answer(backend.expectOne(signOutUrl), null);

		expect(page.querySelector("app-account-credits")).toBeNull();
		expect(await TestBed.inject(Router).navigateByUrl("/user")).toBe(true);
	});

	it("moves the focus to the page when a navigation removes the element that had it", async () => {
		await signIn();

		expect(document.activeElement).toBe(document.body);

		await follow("Zur Startseite");

		expect(page.querySelector("main h1")?.textContent).toBe("Übersicht");
		expect(document.activeElement).toBe(page.querySelector("main"));
	});

	it("leaves the focus where the page of an account puts it", async () => {
		await signIn();
		await follow("User");
		await searchAccount();
		await follow(`Auswählen: Erika Beispiel, ${account.accountId}`);

		expect(document.activeElement?.textContent).toBe("Gewähltes Konto");

		await follow("Anderes Konto wählen");

		expect(document.activeElement).toBe(page.querySelector("main"));
	});

	it("leaves the focus in the navigation", async () => {
		await signIn();
		await follow("Technik");

		expect(page.querySelector("main h1")?.textContent).toBe("Technik");
		expect(document.activeElement).toBe(findLink("Technik"));
	});

	it("shows each setting on exactly one page, also one per product and one it does not know", async () => {
		const pages = {
			"Credits & Preise": [
				"StartingCredits",
				"RefineShoppingListItemPrice",
				"SubscriptionQuota.prodExample",
			],
			"Abo & Teilen": [
				"SharedSubscriptionMaximumPersons",
				"SharedSubscriptionInvitationLifetime",
				"SharedSubscriptionJoinLifetime",
				"SubscriptionShareable.prodExample",
			],
			Technik: [
				"RenewalTolerance",
				"DepletionTolerance",
				"RevenueCatEventRetention",
				"RevenueCatDeletionRetention",
				"SomethingNew",
			],
		};
		const names = Object.values(pages).flat();
		await signIn();

		for (const [label, expected] of Object.entries(pages)) {
			await click(label);
			await answer(backend.expectOne(adminUrl), {
				appliesWithinSeconds: 90,
				settings: names.map((name) => ({
					name,
					kind: "integer",
					minimum: "3",
					maximum: "4000",
					value: "1234",
					storedValue: "1234",
					isValid: true,
				})),
			} satisfies SettingList);

			expect(page.querySelector("main h1")?.textContent).toBe(label);
			expect(
				Array.from(page.querySelectorAll("tbody"), ({ textContent }) =>
					names.find((name) => textContent?.includes(name)),
				),
			).toEqual(expected);
		}
	});

	it("says above the pages of the AI that it is paused until a person starts it again", async () => {
		const pauseUrl = `${apiOrigin}/v1/admin/ai/pause`;
		const readNotice = () => readTexts("main > app-ai-pause-notice p");
		const paused = {
			isPaused: true,
			appliesWithinSeconds: 65,
			changes: [],
		} satisfies AiPauseDetails;
		const started = { ...paused, isPaused: false } satisfies AiPauseDetails;
		await signIn();
		await follow("Modelle");
		await answer(backend.expectOne(pauseUrl), paused);

		expect(readNotice()).toEqual([
			"Die KI pausiert für alle Konten. Zur KI-Pause",
		]);

		await follow("Zur KI-Pause");
		await answer(backend.expectOne(pauseUrl), paused);

		expect(page.querySelector("main h1")?.textContent).toBe("KI-Pause");
		expect(readNotice()).toEqual([]);

		fill(findInputs()[0], "Behoben");
		await settle();
		await click("KI wieder starten");
		await click("Starten");
		await answer(backend.expectOne(`${pauseUrl}-changes`), started);
		await answer(backend.expectOne(pauseUrl), started);
		await follow("Übersicht");
		await answer(backend.expectOne(pauseUrl), started);

		expect(page.querySelector("main h1")?.textContent).toBe("Übersicht");
		expect(readNotice()).toEqual([]);
	});

	it("closes an open confirmation without sending anything when the session ends", async () => {
		await signIn();
		await TestBed.inject(Router).navigateByUrl("/credits-preise");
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

	it("says that it signs out, sends nothing twice, and stays signed in when it fails", async () => {
		await signIn();
		await signOut();
		await copyAccountId();
		await signOut();

		expect(readProgress()).toEqual(["Du wirst abgemeldet."]);

		await refuse(backend.expectOne(signOutUrl), 500);

		expect(readProgress()).toEqual([]);
		expect(page.querySelector("[role=alert]")?.textContent).toContain(
			"Das Abmelden ist fehlgeschlagen",
		);
		expect(await readAccountMenu()).toContain("account-1");
		expect(readAlerts()).toEqual([]);
	});

	it("copies the account id from the menu and forgets the outcome once the menu opens again", async () => {
		const writeText = vi
			.fn()
			.mockResolvedValueOnce(undefined)
			.mockRejectedValueOnce(new DOMException("", "NotAllowedError"));
		vi.stubGlobal("navigator", { clipboard: { writeText } });
		await signIn();
		await copyAccountId();

		expect(writeText).toHaveBeenCalledExactlyOnceWith("account-1");
		expect(readTexts("header [role=status]")).toEqual(["Konto-ID kopiert."]);

		await copyAccountId();

		expect(readTexts("header [role=status]")).toEqual([""]);
		expect(readAlerts()).toEqual([
			"Das Kopieren ist fehlgeschlagen. Öffne das Menü noch einmal, markiere die Konto-ID und kopiere sie selbst.",
		]);

		await click("Konto");

		expect(readAlerts()).toEqual([]);
	});

	it("collapses the navigation without leaving a cookie", async () => {
		await signIn();
		await click("Navigation ein- oder ausklappen");

		expect(
			findButton("Navigation ein- oder ausklappen").getAttribute(
				"aria-expanded",
			),
		).toBe("false");
		expect(document.cookie).toBe("");
	});

	it("opens the navigation of the phone and closes it with its button and with a page", async () => {
		usePhone();
		await signIn();
		const toggle = findButton("Navigation ein- oder ausklappen");

		expect(findNavigation()).toBeNull();
		expect(toggle.getAttribute("aria-expanded")).toBe("false");

		await click("Navigation ein- oder ausklappen");

		expect(findNavigation()).not.toBeNull();
		expect(toggle.getAttribute("aria-expanded")).toBe("true");

		await click("Navigation schließen");

		expect(findNavigation()).toBeNull();

		await click("Navigation ein- oder ausklappen");
		await click("Technik");

		expect(findNavigation()).toBeNull();
		expect(page.querySelector("main h1")?.textContent).toBe("Technik");
	});

	it("notices that a step back or the end of the access has closed the navigation of the phone", async () => {
		usePhone();
		TestBed.inject(Router).setUpLocationChangeListener();
		await signIn();
		await TestBed.inject(Router).navigateByUrl("/user");
		await settle();
		await click("Navigation ein- oder ausklappen");

		expect(findNavigation()).not.toBeNull();

		TestBed.inject(Location).back();
		await settle();

		expect(findNavigation()).toBeNull();

		await click("Navigation ein- oder ausklappen");

		expect(findNavigation()).not.toBeNull();

		await refuseAccess(await requestAdminData());

		expect(findNavigation()).toBeNull();

		await click("Erneut prüfen");
		await signIn();

		expect(page.querySelector("main h1")?.textContent).toBe(
			"Seite nicht gefunden",
		);
		expect(findNavigation()).toBeNull();
	});
});
