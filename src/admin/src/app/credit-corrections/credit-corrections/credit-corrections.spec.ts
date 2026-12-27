import { Location } from "@angular/common";
import {
	HttpTestingController,
	type TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { RouterTestingHarness } from "@angular/router/testing";
import {
	accessUrl,
	accountUrl,
	apiOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../../testing/backend";
import {
	accepts,
	answer,
	click,
	fill,
	findButton,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import { AdminAccess } from "../../session/admin-access";
import { Session } from "../../session/session";
import type {
	Account,
	AccountSearchResult,
	BookedCreditCorrection,
} from "../account";

describe("CreditCorrections", () => {
	const accountsUrl = `${apiOrigin}/v1/admin/accounts`;
	const account: Account = {
		accountId: "3f1c0f5e-0000-4000-8000-000000000001",
		displayName: "Erika Beispiel",
		createdAt: Date.parse("2026-02-28T23:30:00Z"),
		balance: 100,
		isPaidByOther: false,
		isRefundLocked: false,
	};
	const ownAccountId = "3f1c0f5e-0000-4000-8000-0000000000ff";
	const correction: BookedCreditCorrection = {
		amount: 1500,
		reason: "Kulanz",
		bookedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		authorDisplayName: "Max Muster",
	};
	const kept = "Es wurde nichts gebucht. Deine Eingabe ist noch da";
	const unanswered =
		"Es ist unklar, ob die Korrektur gebucht wurde. Deine Eingabe ist noch da. Schickst du sie unverändert noch einmal ab, wird sie trotzdem nur einmal gebucht.";
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		TestBed.inject(AdminAccess);
		void TestBed.inject(Session).restore();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
		backend.expectOne(accountUrl).flush({ id: ownAccountId });
		await settle();
		backend
			.expectOne(accessUrl)
			.flush(null, { status: 204, statusText: "No Content" });
		const harness = await RouterTestingHarness.create("/credits");
		page = harness.fixture.nativeElement;
		TestBed.inject(Router).setUpLocationChangeListener();
		await settle();
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const expectSearch = () => backend.expectOne(`${accountsUrl}/search`);

	const expectLoad = () => backend.expectOne(`${accountsUrl}/credits`);

	const expectCorrection = () =>
		backend.expectOne(`${accountsUrl}/credit-corrections`);

	const readOperationId = ({ request }: TestRequest) =>
		request.headers.get("Murmli-Operation-Id");

	const readAddress = () => TestBed.inject(Location).path(true);

	async function open(address: string): Promise<void> {
		await TestBed.inject(Router).navigateByUrl(address);
		await settle();
	}

	async function goBack(steps = 1): Promise<void> {
		TestBed.inject(Location).historyGo(-steps);
		await settle();
	}

	const showAccount = (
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

	/** Without a direction nothing changes the one chosen before. */
	async function enter(
		direction: "Gutschrift" | "Abzug" | null,
		amount: string,
		reason: string,
	): Promise<void> {
		const [credit, deduction, amountInput, reasonInput] = findInputs();
		if (direction !== null) {
			const chosen = direction === "Abzug" ? deduction : credit;
			chosen.checked = true;
			chosen.dispatchEvent(new Event("input"));
		}
		fill(amountInput, amount);
		fill(reasonInput, reason);
		await settle();
	}

	const readEntry = () => {
		const [credit, deduction, amount, reason] = findInputs();
		return [credit.checked, deduction.checked, amount.value, reason.value];
	};

	async function openOwnAccount(
		...state: Parameters<typeof showAccount>
	): Promise<void> {
		await click("Mein Konto");
		await showAccount(...state);
	}

	async function submit(...entry: Parameters<typeof enter>): Promise<void> {
		await enter(...entry);
		await click("Korrigieren");
	}

	async function send(
		...entry: Parameters<typeof enter>
	): Promise<TestRequest> {
		await submit(...entry);
		await showAccount();
		await click(entry[0] === "Abzug" ? "Abziehen" : "Gutschreiben");
		return expectCorrection();
	}

	const sendCredit = (amount = "50") => send("Gutschrift", amount, "Kulanz");

	const readHits = () =>
		Array.from(page.querySelectorAll("tbody tr"), (hit) =>
			readTexts("p, td:not(:last-child)", hit),
		);

	const readAccount = () => readTexts("[data-slot=card-header] :is(p, dt, dd)");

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
			expect(readAddress()).toBe("/credits");

			await click(`Auswählen: Erika Beispiel, ${twin.accountId}`);
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: twin.accountId });
			expect(document.activeElement?.textContent).toBe("Gewähltes Konto");

			await answer(load, { account: twin, corrections: [] });

			expect(readHits()).toEqual([]);
			expect(readAccount()).toEqual([
				"Erika Beispiel",
				twin.accountId,
				"Angelegt am 01.03.2026",
				"Kontostand",
				"-1.234",
			]);
			expect(readAddress()).toBe(`/credits/${twin.accountId}`);
			expect(document.title).toBe("Credits korrigieren – Murmli Admin");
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

				expect(readAddress()).toBe("/credits");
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

	describe("account", () => {
		it("opens the own account directly and lists its corrections", async () => {
			await click("Mein Konto");
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: ownAccountId });

			await answer(load, {
				account: { ...account, accountId: ownAccountId, displayName: null },
				corrections: [
					{ ...correction, amount: -30, authorDisplayName: null },
					correction,
				],
			});

			expect(readAccount().slice(0, 2)).toEqual([
				"Ohne Anzeigenamen",
				ownAccountId,
			]);
			expect(readHistory()).toEqual([
				["03.02.2026, 04:05 Uhr, Gelöschtes Konto", "-30", "Kulanz"],
				["03.02.2026, 04:05 Uhr, Max Muster", "+1.500", "Kulanz"],
			]);
		});

		it("opens the account of an address with capital letters", async () => {
			const accountId = account.accountId.toUpperCase();
			await open(`/credits/${accountId}`);
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId });

			await answer(load, { account, corrections: [] });

			expect(readAccount()).toContain(account.accountId);
		});

		it.each([
			"Erika",
			`${account.accountId}0`,
			`${account.accountId};accountId=${ownAccountId}`,
		])("finds no page at the address of no account: %s", async (segment) => {
			await open(`/credits/${segment}`);

			expect(readTexts("h1")).toEqual(["Seite nicht gefunden"]);
		});

		it("keeps nothing of an account when the history leads directly to another", async () => {
			await open(`/credits/${account.accountId}`);
			await showAccount();
			await click("Anderes Konto wählen");
			await openOwnAccount();
			const first = await sendCredit();
			await loseAnswer(first);
			const late = expectLoad();

			expect(readAlerts()).toEqual([unanswered]);

			await goBack(2);
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: account.accountId });

			await answer(late, {
				account: { ...account, accountId: ownAccountId },
				corrections: [correction],
			});

			expect(readAccount()).toEqual([]);

			await answer(load, { account, corrections: [] });

			expect(readAlerts()).toEqual([]);
			expect(readEntry()).toEqual([false, false, "", ""]);
			expect(page.textContent).not.toContain(correction.reason);

			const second = await sendCredit();

			expect(second.request.body.accountId).toBe(account.accountId);
			expect(readOperationId(second)).not.toBe(readOperationId(first));

			await loseAnswer(second);
			await showAccount();
		});

		it("says when somebody else pays for the account", async () => {
			const note = "Für dieses Konto bezahlt gerade ein anderes.";
			await openOwnAccount();

			expect(page.textContent).not.toContain(note);

			await click("Anderes Konto wählen");
			await openOwnAccount({ isPaidByOther: true });

			expect(page.textContent).toContain(note);
			expect(findButton("Korrigieren")).not.toBeNull();
		});

		it("has no form for an account locked after a refund", async () => {
			await openOwnAccount({ isRefundLocked: true }, [correction]);

			expect(page.querySelector("form")).toBeNull();
			expect(page.textContent).toContain(
				"Dieses Konto ist nach einer Erstattung gesperrt.",
			);
			expect(readHistory()).toHaveLength(1);
		});

		it("offers a retry when the account cannot be loaded", async () => {
			await click("Mein Konto");
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual(["Das Konto konnte nicht geladen werden."]);

			findButton("Erneut versuchen").focus();
			await click("Erneut versuchen");

			expect(document.activeElement?.textContent).toBe("Gewähltes Konto");

			await showAccount();

			expect(readAlerts()).toEqual([]);
			expect(readAccount()).toContain(account.accountId);
		});
	});

	describe("correction", () => {
		it.each([
			["Gutschrift", "Credits gutschreiben?", "Gutschreiben", 1500, "1.600"],
			["Abzug", "Credits abziehen?", "Abziehen", -100, "0"],
		] as const)(
			"asks before it books and shows the current balance before and after: %s",
			async (direction, heading, confirmLabel, amount, balanceAfter) => {
				const entry = amount === 1500 ? "1.500" : "100";
				await openOwnAccount({ balance: 5000 });
				await submit(direction, entry, " Kulanz ");

				expect(readDialog()).toBeNull();

				await showAccount();

				expect(readDialog()).toEqual([
					heading,
					"Erika Beispiel",
					account.accountId,
					direction,
					entry,
					"Kulanz",
					"100",
					balanceAfter,
				]);

				await click(confirmLabel);
				const call = expectCorrection();

				expect(call.request.body).toEqual({
					accountId: ownAccountId,
					amount,
					reason: "Kulanz",
				});
				expect(readOperationId(call)).toMatch(
					/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/,
				);

				call.flush(account);
				await settle();
				await showAccount();
			},
		);

		it("books what the confirmation shows when the amount changes between the submit and the next rendering", async () => {
			await openOwnAccount();
			await enter("Gutschrift", "10", "Kulanz");
			findButton("Korrigieren").click();
			fill(findInputs()[2], "100");
			await settle();
			await showAccount({ balance: 500 });

			expect(readDialog()?.slice(4)).toEqual(["100", "Kulanz", "500", "600"]);

			await click("Gutschreiben");
			const call = expectCorrection();

			expect(call.request.body.amount).toBe(100);

			await answer(call, { ...account, balance: 600 });
			await showAccount({ balance: 600 });
		});

		it("shows the balance of the answer at once, then the new entry, and empties the form", async () => {
			await openOwnAccount();
			await answer(await sendCredit("1500"), { ...account, balance: 1590 });

			expect(readTexts("[role=status]")).toEqual([
				"Die Korrektur ist gebucht, der Kontostand beträgt jetzt 1.590.",
			]);
			expect(readAccount().at(-1)).toBe("1.590");
			expect(readEntry()).toEqual([false, false, "", ""]);

			await showAccount({ balance: 1590 }, [correction]);

			expect(readHistory()).toEqual([
				["03.02.2026, 04:05 Uhr, Max Muster", "+1.500", "Kulanz"],
			]);
			expect(readAlerts()).toEqual([]);
		});

		it("keeps the balance of the answer when the account cannot be loaded again", async () => {
			await openOwnAccount();
			await answer(await sendCredit(), { ...account, balance: 150 });
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([
				"Das Konto konnte nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.",
			]);
			expect(readAccount().at(-1)).toBe("150");

			await click("Konto neu laden");
			await showAccount({ balance: 150 }, [correction]);

			expect(readAlerts()).toEqual([]);
			expect(readHistory()).toHaveLength(1);
		});

		it("says that it loads the account again, sends nothing twice and reports another failure", async () => {
			const booked =
				"Die Korrektur ist gebucht, der Kontostand beträgt jetzt 150.";
			await openOwnAccount();
			await answer(await sendCredit(), { ...account, balance: 150 });

			expect(readTexts("[role=status]")).toEqual([booked]);

			await refuse(expectLoad(), 503);
			const button = findButton("Konto neu laden");
			button.focus();
			await click("Konto neu laden");
			await click("Konto neu laden");

			expect(readTexts("[role=status]")).toEqual([
				"Das Konto wird neu geladen.",
				booked,
			]);
			expect(readAlerts()).toEqual([]);

			await refuse(expectLoad(), 503);

			expect(readTexts("[role=status]")).toEqual([booked]);
			expect(readAlerts()).toEqual([
				"Das Konto konnte nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.",
			]);
			expect(document.activeElement).toBe(button);

			await click("Konto neu laden");
			await showAccount({ balance: 150 }, [correction]);

			expect(document.activeElement?.textContent).toBe("Gewähltes Konto");
		});

		it("explains every missing entry and focuses the first", async () => {
			await openOwnAccount();
			await answer(await sendCredit(), account);
			await showAccount();

			expect(readTexts("[role=status]")).toHaveLength(1);

			await submit(null, "1000001", " ");

			expect(readTexts("[role=status]")).toEqual([]);
			expect(readAlerts()).toEqual([
				"Wähle Gutschrift oder Abzug.",
				"Gib eine ganze Zahl von 1 bis 1.000.000 ein.",
				"Gib eine Begründung ein.",
			]);
			expect(readDialog()).toBeNull();
			expect(document.activeElement).toBe(findInputs()[0]);

			await submit("Gutschrift", "1", "x".repeat(201));

			expect(readAlerts()).toEqual([
				"Die Begründung darf höchstens 200 Zeichen haben.",
			]);

			await submit("Gutschrift", "1", "x".repeat(200));
			await showAccount();

			expect(readAlerts()).toEqual([]);
			expect(readDialog()).not.toBeNull();
		});

		it.each([
			["entering an amount", () => enter(null, "0", "")],
			["submitting the empty form", () => click("Korrigieren")],
		])(
			"never shows the success of the last correction next to an error of the next: %s",
			async (_, continueWithError) => {
				await openOwnAccount();
				await answer(await sendCredit(), account);
				await showAccount();

				expect(readTexts("[role=status]")).toHaveLength(1);
				expect(readAlerts()).toEqual([]);

				await continueWithError();

				expect(readTexts("[role=status]")).toEqual([]);
				expect(readAlerts()).toContain(
					"Gib eine ganze Zahl von 1 bis 1.000.000 ein.",
				);
			},
		);

		it("takes no typed comma in the amount", async () => {
			await openOwnAccount();

			expect(accepts(findInputs()[2], ",")).toBe(false);
		});

		it("explains amount and reason as soon as they are invalid, a missing direction only after the submit, and withdraws the messages once they are valid", async () => {
			await openOwnAccount();

			expect(readAlerts()).toEqual([]);

			await enter(null, "0", " ");

			expect(readAlerts()).toEqual([
				"Gib eine ganze Zahl von 1 bis 1.000.000 ein.",
				"Gib eine Begründung ein.",
			]);

			await enter(null, "1", "Kulanz");

			expect(readAlerts()).toEqual([]);
		});

		it("refuses a deduction above the balance only after asking for the current one", async () => {
			await openOwnAccount();
			await submit("Abzug", "101", "Kulanz");

			expect(readDialog()).toBeNull();
			expect(readAlerts()).toEqual([]);

			await showAccount({ balance: 90 });

			expect(readAlerts()).toEqual([
				`Der Kontostand reicht für diesen Abzug nicht, er beträgt 90. ${kept}.`,
			]);
			expect(readEntry()).toEqual([false, true, "101", "Kulanz"]);

			await click("Korrigieren");
			await showAccount({ balance: 101 });

			expect(readAlerts()).toEqual([]);
			expect(readDialog()?.slice(-2)).toEqual(["101", "0"]);
		});

		it("locks the entry while a request runs and sends nothing twice", async () => {
			const readLocks = () =>
				findInputs().map((input) => input.disabled || input.readOnly);
			await openOwnAccount();
			await submit("Abzug", "101", "Kulanz");
			await click("Anderes Konto wählen");

			expect(readLocks()).toEqual([true, true, true, true]);

			await showAccount({ balance: 200 });

			expect(readLocks()).toEqual([false, false, false, false]);

			await click("Abziehen");
			await click("Korrigieren");
			await click("Anderes Konto wählen");

			expect(readLocks()).toEqual([true, true, true, true]);

			await loseAnswer(expectCorrection());

			expect(readLocks()).toEqual([false, false, false, false]);

			await showAccount();
		});

		it("does not refuse a deduction when the current balance cannot be loaded", async () => {
			await openOwnAccount();
			await submit("Abzug", "101", "Kulanz");
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toContain(
				`Der aktuelle Kontostand konnte nicht geladen werden. ${kept}, bitte versuche es erneut.`,
			);
			expect(readEntry()).toEqual([false, true, "101", "Kulanz"]);
		});

		it.each([
			{
				isMissing: true,
				message: "Dieses Konto gibt es nicht oder nicht mehr.",
			},
			{
				isMissing: false,
				message: "Dieses Konto ist nach einer Erstattung gesperrt.",
			},
		])(
			"asks nothing when the check of the balance finds out: $message",
			async ({ isMissing, message }) => {
				await openOwnAccount();
				await submit("Abzug", "101", "Kulanz");
				await (isMissing
					? refuse(expectLoad(), 404, "account-not-found")
					: showAccount({ balance: 200, isRefundLocked: true }));

				expect(readDialog()).toBeNull();
				expect(page.querySelector("form")).toBeNull();
				expect(page.textContent).toContain(message);
			},
		);

		it("asks nothing when the person has left the page before the check of the balance ends", async () => {
			await openOwnAccount();
			await submit("Abzug", "10", "Kulanz");
			await open("/irgendwas");
			await showAccount();

			expect(document.querySelector(".cdk-overlay-backdrop")).toBeNull();
		});

		it("takes the current balance from the refusal and keeps the entry", async () => {
			await openOwnAccount();
			await refuse(
				await send("Abzug", "60", "Kulanz"),
				409,
				"credit-balance-insufficient",
				{ balance: 40 },
			);

			expect(readAlerts()).toEqual([
				`Der Kontostand reicht für diesen Abzug nicht, er beträgt 40. ${kept}.`,
			]);
			expect(readAccount().at(-1)).toBe("40");
			expect(readEntry()).toEqual([false, true, "60", "Kulanz"]);
		});

		it("loads the account again when it was locked meanwhile", async () => {
			await openOwnAccount();
			await refuse(await sendCredit(), 409, "credit-balance-locked");

			expect(readAlerts()).toEqual([
				"Das Konto wurde inzwischen gesperrt. Es wurde nichts gebucht.",
			]);
			expect(page.querySelector("form")).toBeNull();

			await showAccount({ balance: 0, isRefundLocked: true });

			expect(readAccount().at(-1)).toBe("0");
			expect(readAlerts()).toHaveLength(1);
		});

		it.each([
			[404, "account-not-found"],
			[410, "account-gone"],
		])(
			"loads the account again when it was deleted meanwhile (%i %s)",
			async (status, type) => {
				const message =
					"Dieses Konto gibt es nicht oder nicht mehr. Seine Credits lassen sich nicht korrigieren.";
				await openOwnAccount();
				await refuse(await sendCredit(), status, type);

				expect(readAlerts()).toEqual([message]);

				await refuse(expectLoad(), status, type);

				expect(readAlerts()).toEqual([message]);
				expect(readAccount()).toEqual([]);
				expect(page.querySelector("form")).toBeNull();
			},
		);
	});

	describe("operation id", () => {
		const loseFirst = async () => {
			const first = await sendCredit();
			const operationId = readOperationId(first);
			await loseAnswer(first);
			await showAccount();
			return operationId;
		};

		it.each([
			["no answer", loseAnswer],
			["503", (call: TestRequest) => refuse(call, 503)],
		])(
			"stays the same when the same correction is sent again after %s",
			async (_, fail) => {
				await openOwnAccount();
				const first = await sendCredit();
				await fail(first);
				await showAccount({ balance: 150 }, [correction]);

				expect(readAlerts()).toEqual([unanswered]);
				expect(readHistory()).toHaveLength(1);

				await click("Korrigieren");
				await click("Abbrechen");

				expect(readAlerts()).toEqual([unanswered]);

				await click("Korrigieren");

				expect(readDialog()?.slice(-2)).toEqual(["100", "150"]);

				await click("Gutschreiben");
				const second = expectCorrection();

				expect(second.request.body).toEqual(first.request.body);
				expect(readOperationId(second)).toBe(readOperationId(first));

				await answer(second, { ...account, balance: 150 });
				await showAccount({ balance: 150 }, [correction]);

				expect(readAlerts()).toEqual([]);

				const third = await sendCredit();

				expect(readOperationId(third)).not.toBe(readOperationId(first));

				await loseAnswer(third);
				await showAccount();
			},
		);

		it("keeps the balance from before the first attempt, the current one may contain it", async () => {
			await openOwnAccount();
			const first = await send("Abzug", "60", "Kulanz");
			await loseAnswer(first);
			await showAccount({ balance: 40 });
			await click("Korrigieren");

			expect(readDialog()?.slice(-2)).toEqual(["100", "40"]);

			await click("Abziehen");
			const second = expectCorrection();

			expect(readOperationId(second)).toBe(readOperationId(first));

			await loseAnswer(second);
			await showAccount({ balance: 40 });
		});

		it("survives the refusal of another correction", async () => {
			await openOwnAccount();
			const first = await send("Abzug", "40", "Kulanz");
			await loseAnswer(first);
			await showAccount();
			await refuse(
				await send("Abzug", "100", "Kulanz"),
				409,
				"credit-balance-insufficient",
				{ balance: 60 },
			);
			await submit("Abzug", "40", "Kulanz");

			expect(readDialog()?.slice(-2)).toEqual(["100", "60"]);

			await click("Abziehen");
			const third = expectCorrection();

			expect(readOperationId(third)).toBe(readOperationId(first));

			await loseAnswer(third);
			await showAccount();
		});

		it.each([
			["amount", ["Gutschrift", "51", "Kulanz"]],
			["reason", ["Gutschrift", "50", "Test"]],
			["direction", ["Abzug", "50", "Kulanz"]],
		] as const)(
			"is new for another %s",
			async (_, [direction, amount, reason]) => {
				await openOwnAccount();
				const first = await loseFirst();
				const second = await send(direction, amount, reason);

				expect(readOperationId(second)).not.toBe(first);

				await loseAnswer(second);
				await showAccount();
			},
		);

		it("is new after a refusal", async () => {
			await openOwnAccount();
			const operationId = await loseFirst();
			await click("Korrigieren");
			await click("Gutschreiben");
			await refuse(expectCorrection(), 400, "invalid-request");

			expect(readAlerts()).toEqual([
				`Der Server hat die Korrektur abgelehnt. ${kept}, bitte prüfe sie.`,
			]);

			await click("Korrigieren");
			await showAccount();
			await click("Gutschreiben");
			const third = expectCorrection();

			expect(readOperationId(third)).not.toBe(operationId);

			await loseAnswer(third);
			await showAccount();
		});

		it.each([
			["408", () => refuse(expectCorrection(), 408)],
			[
				"401 even with a renewed token",
				async () => {
					await refuse(expectCorrection(), 401);
					await answer(backend.expectOne(tokenUrl), {
						token: createAccessToken(),
					});
					await refuse(expectCorrection(), 401);
				},
			],
		])(
			"survives a %s, which says nothing about the first attempt",
			async (_, fail) => {
				await openOwnAccount();
				const operationId = await loseFirst();
				await click("Korrigieren");
				await click("Gutschreiben");
				await fail();
				await showAccount();

				expect(readAlerts()).toEqual([unanswered]);

				await click("Korrigieren");
				await click("Gutschreiben");
				const third = expectCorrection();

				expect(readOperationId(third)).toBe(operationId);

				await loseAnswer(third);
				await showAccount();
			},
		);

		it("survives a refused renewal of the token, which says nothing about the first attempt", async () => {
			await openOwnAccount();
			const operationId = await loseFirst();
			await vi.advanceTimersByTimeAsync(15 * 60 * 1000);
			await click("Korrigieren");
			await click("Gutschreiben");
			await refuse(backend.expectOne(tokenUrl), 429);
			await answer(backend.expectOne(tokenUrl), { token: createAccessToken() });
			await showAccount();

			expect(readAlerts()).toEqual([unanswered]);

			await click("Korrigieren");
			await click("Gutschreiben");
			const third = expectCorrection();

			expect(readOperationId(third)).toBe(operationId);

			await loseAnswer(third);
			await showAccount();
		});
	});
});
