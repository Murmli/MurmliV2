import { Location } from "@angular/common";
import type {
	HttpTestingController,
	TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { RouterTestingHarness } from "@angular/router/testing";
import { apiOrigin, signIn } from "../../../testing/backend";
import {
	answer,
	click,
	fill,
	findButton,
	loseAnswer,
	readAlerts,
	readDialog,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type {
	Account,
	AccountSearchResult,
	BookedCreditCorrection,
	ListedAccounts,
} from "../account";

describe("Users", () => {
	const accountsUrl = `${apiOrigin}/v1/admin/accounts`;
	const listUrls = ["admins", "ai-locked", "locked"].map(
		(list) => `${accountsUrl}/${list}`,
	);
	const account: Account = {
		accountId: "3f1c0f5e-0000-4000-8000-000000000001",
		displayName: "Erika Beispiel",
		createdAt: Date.parse("2026-02-28T23:30:00Z"),
		balance: 100,
		isPaidByOther: false,
		isRefundLocked: false,
		isLocked: false,
	};
	const ownAccountId = "3f1c0f5e-0000-4000-8000-0000000000ff";
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn(ownAccountId);
		const harness = await RouterTestingHarness.create("/user");
		page = harness.fixture.nativeElement;
		TestBed.inject(Router).setUpLocationChangeListener();
		await settle();
		for (const url of listUrls) {
			await answer(backend.expectOne(url), { accounts: [] });
		}
	});

	afterEach(() => {
		vi.useRealTimers();
		// Every return to the search asks for them again
		for (const url of listUrls) {
			backend.match(url);
		}
		backend.verify();
	});

	const expectSearch = () => backend.expectOne(`${accountsUrl}/search`);

	const expectLoad = () => backend.expectOne(`${accountsUrl}/credits`);

	const expectCorrection = () =>
		backend.expectOne(`${accountsUrl}/credit-corrections`);

	const readAddress = () => TestBed.inject(Location).path(true);

	async function open(address: string): Promise<void> {
		await TestBed.inject(Router).navigateByUrl(address);
		await settle();
	}

	async function goBack(steps = 1): Promise<void> {
		TestBed.inject(Location).historyGo(-steps);
		await settle();
	}

	const showAccount = (changes: Partial<Account> = {}) =>
		answer(expectSearch(), {
			accounts: [{ ...account, ...changes }],
			hasMore: false,
		});

	const showCredits = (
		changes: Partial<Account> = {},
		corrections: BookedCreditCorrection[] = [],
	) =>
		answer(expectLoad(), { account: { ...account, ...changes }, corrections });

	const findInputs = () =>
		Array.from(page.querySelectorAll<HTMLInputElement>("form input"));

	async function search(term: string): Promise<void> {
		fill(findInputs()[0], term);
		await settle();
		await click("Suchen");
	}

	async function openCredits(): Promise<void> {
		await click("Mein Konto");
		await showAccount();
		await click("Credits");
		await showCredits();
	}

	/** Until the answer to the correction. */
	async function sendCredit(): Promise<TestRequest> {
		const [credit, , amount, reason] = findInputs();
		credit.checked = true;
		credit.dispatchEvent(new Event("input"));
		fill(amount, "50");
		fill(reason, "Kulanz");
		await settle();
		await click("Korrigieren");
		await showCredits();
		await click("Gutschreiben");
		return expectCorrection();
	}

	const readHits = () =>
		Array.from(page.querySelectorAll("tbody tr"), (hit) =>
			readTexts("p, td:not(:last-child)", hit),
		);

	const readAccount = () => readTexts("app-account-page > section p");

	describe("search", () => {
		it("finds accounts and opens the chosen one at its address, which never contains the term", async () => {
			const twin = {
				...account,
				accountId: "3f1c0f5e-0000-4000-8000-000000000002",
				balance: -1234,
			};
			await search(" Erika ");
			const call = expectSearch();

			expect(call.request.body).toEqual({ term: "Erika" });

			await answer(call, {
				accounts: [account, twin],
				hasMore: false,
			} satisfies AccountSearchResult);

			expect(readTexts("[role=status]")).toEqual(["2 Konten gefunden."]);
			expect(readHits()).toEqual([
				[
					"Erika Beispiel",
					account.accountId,
					"Angelegt am 01.03.2026",
					"Kontostand 100",
				],
				[
					"Erika Beispiel",
					twin.accountId,
					"Angelegt am 01.03.2026",
					"Kontostand -1.234",
				],
			]);
			expect(readAddress()).toBe("/user");

			await click(`Auswählen: Erika Beispiel, ${twin.accountId}`);
			const load = expectSearch();

			expect(load.request.body).toEqual({ term: twin.accountId });
			expect(document.activeElement?.textContent).toBe("Gewähltes Konto");

			await answer(load, { accounts: [twin], hasMore: false });

			expect(readAccount()).toEqual([
				"Erika Beispiel",
				twin.accountId,
				"Angelegt am 01.03.2026",
			]);
			expect(readAddress()).toBe(`/user/${twin.accountId}`);
			expect(document.title).toBe("Konto – Murmli Admin");
		});

		it("opens the account of a whole id at once, and the way back leads to the hits from before", async () => {
			await search("Erika");
			await showAccount();
			await search(` ${account.accountId} `);
			const load = expectSearch();

			expect(readAddress()).toBe(`/user/${account.accountId}`);
			expect(load.request.body).toEqual({ term: account.accountId });

			await answer(load, { accounts: [account], hasMore: false });

			expect(readAccount()).toContain(account.accountId);

			await goBack();

			expect(readAddress()).toBe("/user");
			expect(findInputs()[0].value).toBe("Erika");
			expect(readHits()).toHaveLength(1);

			await showAccount();
		});

		it("says for an unknown id that an account begins with the first sign-in", async () => {
			await search(account.accountId);
			await answer(expectSearch(), { accounts: [], hasMore: false });

			expect(readAlerts()).toEqual([
				"Zu dieser Konto-ID gibt es kein Konto. Ein Konto entsteht erst mit der ersten Anmeldung. Vielleicht wurde es auch gelöscht.",
			]);
			expect(readTexts("nav a")).toEqual([]);
		});

		it("asks to refine the search when there are more accounts", async () => {
			await search("Erika");
			await answer(expectSearch(), { accounts: [account], hasMore: true });

			expect(readTexts("[role=status]")).toEqual([
				"Hier stehen nur die ersten 1 Konten, es gibt weitere. Grenze die Suche mit mehr vom Anzeigenamen oder der Konto-ID ein.",
			]);
		});

		it("says when there is no account", async () => {
			await search("niemand");
			await answer(expectSearch(), { accounts: [], hasMore: false });

			expect(readTexts("[role=status]")).toEqual(["Kein Konto gefunden."]);
		});

		it("explains a term it cannot search for", async () => {
			const message =
				"Danach lässt sich nicht suchen. Gib einen Teil des Anzeigenamens oder die ganze Konto-ID ein.";
			await search(" ");

			expect(readAlerts()).toEqual([message]);
			expect(document.activeElement).toBe(findInputs()[0]);

			await search("x".repeat(41));

			expect(readAlerts()).toEqual([]);

			await refuse(expectSearch(), 400, "invalid-request");

			expect(readAlerts()).toEqual([message]);
		});

		it("offers a retry when the search fails", async () => {
			await search("Erika");
			await refuse(expectSearch(), 503);

			expect(readAlerts()).toEqual(["Die Suche ist fehlgeschlagen."]);

			await click("Erneut versuchen");
			await answer(expectSearch(), { accounts: [account], hasMore: false });

			expect(readTexts("[role=status]")).toEqual(["1 Konto gefunden."]);
		});

		it.each([
			["the link", () => click("Anderes Konto wählen")],
			["the back button", goBack],
		])(
			"shows term and hits at once after the return with %s and searches again, the balances may have changed",
			async (_, leave) => {
				await search("Erika");
				await answer(expectSearch(), { accounts: [account], hasMore: false });
				await click(`Auswählen: Erika Beispiel, ${account.accountId}`);
				await showAccount();
				await leave();

				expect(readAddress()).toBe("/user");
				expect(findInputs()[0].value).toBe("Erika");
				expect(readHits()[0]).toContain("Kontostand 100");

				const call = expectSearch();

				expect(call.request.body).toEqual({ term: "Erika" });

				await answer(call, {
					accounts: [{ ...account, balance: 7 }],
					hasMore: false,
				});

				expect(readHits()[0]).toContain("Kontostand 7");
			},
		);
	});

	describe.each([
		{ heading: "Konten mit Zugang", path: "admins" },
		{ heading: "Konten mit gesperrter KI", path: "ai-locked" },
		{ heading: "Gesperrte Konten", path: "locked" },
	])("list: $heading", ({ heading, path }) => {
		const expectList = () => backend.expectOne(`${accountsUrl}/${path}`);

		const readList = () =>
			Array.from(page.querySelectorAll("app-account-list"))
				.filter((list) => readTexts("h2", list)[0] === heading)
				.flatMap((list) =>
					Array.from(list.querySelectorAll("li"), (entry) =>
						readTexts("p", entry),
					),
				);

		async function returnToSearch(): Promise<void> {
			await open(`/user/${account.accountId}`);
			await showAccount();
			await click("Anderes Konto wählen");
		}

		it("shows all accounts anew on every visit, and an entry leads to the account", async () => {
			const twin = "3f1c0f5e-0000-4000-8000-000000000002";
			await returnToSearch();

			expect(readTexts("[role=status]")).toEqual([
				"Die Liste wird geladen.",
				"Die Liste wird geladen.",
				"Die Liste wird geladen.",
			]);

			await answer(expectList(), {
				accounts: [
					{ accountId: account.accountId, displayName: "Erika Beispiel" },
					{ accountId: twin, displayName: null },
				],
			} satisfies ListedAccounts);

			expect(readList()).toEqual([
				["Erika Beispiel", account.accountId],
				["Ohne Anzeigenamen", twin],
			]);

			await click(`Öffnen: Ohne Anzeigenamen, ${twin}`);

			expect(readAddress()).toBe(`/user/${twin}`);

			await showAccount({ accountId: twin });
		});

		it("offers a retry when it cannot be loaded, and the search goes on", async () => {
			const retry = `Liste erneut laden: ${heading}`;
			await returnToSearch();
			await refuse(expectList(), 503);

			expect(readAlerts()).toEqual(["Die Liste konnte nicht geladen werden."]);

			await search("Erika");
			await showAccount();

			expect(readHits()).toHaveLength(1);

			findButton(retry).focus();
			await click(retry);

			expect(readAlerts()).toEqual([]);

			await answer(expectList(), {
				accounts: [{ accountId: ownAccountId, displayName: "Max Muster" }],
			} satisfies ListedAccounts);

			expect(readList()).toEqual([["Max Muster", ownAccountId]]);
			expect(document.activeElement?.textContent).toBe(heading);
		});
	});

	it("says when no account is locked, nor the AI of one", () => {
		expect(readTexts("app-account-list li")).toEqual(
			expect.arrayContaining([
				"Gerade ist für kein Konto die KI gesperrt.",
				"Gerade ist kein Konto gesperrt.",
			]),
		);
	});

	describe("account", () => {
		it("leads from the own account to its credits, at an address of their own", async () => {
			await click("Mein Konto");

			expect(readAddress()).toBe(`/user/${ownAccountId}`);

			await showAccount({ accountId: ownAccountId, displayName: null });

			expect(readAccount().slice(0, 2)).toEqual([
				"Ohne Anzeigenamen",
				ownAccountId,
			]);

			await click("Credits");
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: ownAccountId });
			expect(readAddress()).toBe(`/user/${ownAccountId}/credits`);
			expect(document.title).toBe("Credits – Murmli Admin");
			expect(readAccount()).toContain(ownAccountId);

			await answer(load, { account, corrections: [] });
		});

		it("opens the account of an address with capital letters", async () => {
			await open(`/user/${account.accountId.toUpperCase()}/credits`);
			await showAccount();
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: account.accountId });

			await answer(load, { account, corrections: [] });
		});

		it.each([
			"Erika",
			`${account.accountId}0`,
			`${account.accountId};accountId=${ownAccountId}`,
			`${account.accountId}/irgendwas`,
		])("finds no page at the address of no account: %s", async (path) => {
			await open(`/user/${path}`);

			expect(readTexts("h1")).toEqual(["Seite nicht gefunden"]);
		});

		it.each([`?accountId=${ownAccountId}`, `;accountId=${ownAccountId}`])(
			"never takes another account from the end of an address: %s",
			async (end) => {
				await open(`/user/${account.accountId}/credits${end}`);
				const search = expectSearch();

				expect(search.request.body).toEqual({ term: account.accountId });

				await answer(search, { accounts: [account], hasMore: false });
				const load = expectLoad();

				expect(load.request.body).toEqual({ accountId: account.accountId });

				await answer(load, { account, corrections: [] });
			},
		);

		it("offers a retry when the account cannot be loaded", async () => {
			await click("Mein Konto");
			await refuse(expectSearch(), 503);

			expect(readAlerts()).toEqual(["Das Konto konnte nicht geladen werden."]);

			findButton("Erneut versuchen").focus();
			await click("Erneut versuchen");

			expect(document.activeElement?.textContent).toBe("Gewähltes Konto");

			await showAccount();

			expect(readAlerts()).toEqual([]);
			expect(readAccount()).toContain(account.accountId);
		});

		it("keeps the newer balance when an answer to the credits that were left arrives late", async () => {
			await openCredits();
			await loseAnswer(await sendCredit());
			const late = expectLoad();
			await goBack();
			await click("Verlassen");
			await click("Credits");
			await showCredits({ balance: 150 });
			await answer(late, { account, corrections: [] });

			expect(
				readTexts("app-account-credits [data-slot=card-header] p")[0],
			).toBe("150");
		});

		it("keeps nothing of an account when the history leads directly to another", async () => {
			await open(`/user/${account.accountId}/credits`);
			await showAccount();
			await showCredits();
			await click("Anderes Konto wählen");
			await openCredits();
			const correction = await sendCredit();
			await loseAnswer(correction);
			const late = expectLoad();
			await goBack(3);

			expect(readDialog()?.[0]).toBe("Credits verlassen?");

			await click("Verlassen");
			await answer(late, {
				account: { ...account, displayName: "Zu spät" },
				corrections: [],
			});

			expect(readAccount()).toEqual([]);

			await showAccount();
			await showCredits();

			expect(readAddress()).toBe(`/user/${account.accountId}/credits`);
			expect(readAccount()[0]).toBe("Erika Beispiel");
			expect(readAlerts()).toEqual([]);
			expect(
				findInputs()
					.map(({ value }) => value)
					.slice(2),
			).toEqual(["", ""]);
		});
	});

	describe("leaving the credits", () => {
		const leave = () => click("Anderes Konto wählen");

		async function openUnansweredCorrection(): Promise<void> {
			await openCredits();
			await loseAnswer(await sendCredit());
			await showCredits();
		}

		it.each([
			["runs", async () => {}, "Eine Korrektur läuft noch."],
			[
				"has no answer",
				async (call: TestRequest) => {
					await loseAnswer(call);
					await showCredits();
				},
				"Es ist unklar, ob eine Korrektur gebucht wurde.",
			],
		])(
			"asks while a correction %s, and staying loses nothing",
			async (_, finish, message) => {
				await openCredits();
				const call = await sendCredit();
				await finish(call);
				await leave();

				expect(readDialog()?.[1]).toContain(message);

				await click("Abbrechen");

				expect(readAddress()).toBe(`/user/${ownAccountId}/credits`);
				expect(findInputs()[2].value).toBe("50");

				await leave();
				await click("Verlassen");

				expect(readAddress()).toBe("/user");
			},
		);

		it("says when the running correction ends while it asks", async () => {
			await openCredits();
			const call = await sendCredit();
			await leave();
			await answer(call, account);
			await showCredits();

			expect(readDialog()?.[1]).toBe(
				"Die Korrektur ist inzwischen abgeschlossen. Wie sie ausging, steht auf dieser Seite.",
			);

			await click("Verlassen");

			expect(readAddress()).toBe("/user");
		});

		it("puts a focus that got lost on the page when the person stays", async () => {
			await openUnansweredCorrection();
			(document.activeElement as HTMLElement).blur();
			await goBack();
			await click("Abbrechen");

			expect(document.activeElement?.textContent).toBe("Kontostand");
		});

		it("asks nothing once the correction is booked", async () => {
			await openCredits();
			await answer(await sendCredit(), account);
			await showCredits();
			await leave();

			expect(readDialog()).toBeNull();
			expect(readAddress()).toBe("/user");
		});

		it.each([
			["while it asks", settle],
			["before it can ask", async () => {}],
		])(
			"asks only once when the person steps back again %s",
			async (_, wait) => {
				const goBackTwice = async () => {
					TestBed.inject(Location).back();
					await wait();
					await goBack();
				};
				await openUnansweredCorrection();
				await goBackTwice();
				await click("Abbrechen");

				expect(readDialog()).toBeNull();
				expect(readAddress()).toBe(`/user/${ownAccountId}/credits`);

				await goBackTwice();
				await click("Verlassen");

				expect(readAddress()).toBe("/user");
			},
		);

		it("asks no longer when the person steps forward to the page again", async () => {
			await openUnansweredCorrection();
			await goBack();
			await goBack(-1);

			expect(readDialog()).toBeNull();
			expect(readAddress()).toBe(`/user/${ownAccountId}/credits`);
		});

		it("keeps the history when a person stays after the back button", async () => {
			await openUnansweredCorrection();
			await goBack();

			expect(readDialog()).not.toBeNull();

			await click("Abbrechen");

			expect(readAddress()).toBe(`/user/${ownAccountId}/credits`);

			await goBack();
			await click("Verlassen");

			expect(readAddress()).toBe(`/user/${ownAccountId}`);
		});
	});
});
