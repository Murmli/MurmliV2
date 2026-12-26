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
import { findDialog } from "../../../testing/dialog";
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
		backend.expectOne(accountUrl).flush({ id: "own-account" });
		await settle();
		backend
			.expectOne(accessUrl)
			.flush(null, { status: 204, statusText: "No Content" });
		const harness = await RouterTestingHarness.create("/credits");
		page = harness.fixture.nativeElement;
		document.body.append(page);
		await settle();
	});

	afterEach(() => {
		page.remove();
		vi.useRealTimers();
		backend.verify();
	});

	// Longer than a frame, in which Angular renders
	const settle = () => vi.advanceTimersByTimeAsync(20);

	async function answer(call: TestRequest, body: object): Promise<void> {
		call.flush(body);
		await settle();
	}

	async function refuse(
		call: TestRequest,
		status: number,
		type?: string,
		details?: object,
	): Promise<void> {
		call.flush(
			type ? { type: `tag:murmli.de,2026:${type}`, status, ...details } : null,
			{ status, statusText: "Refused" },
		);
		await settle();
	}

	async function loseAnswer(call: TestRequest): Promise<void> {
		call.error(new ProgressEvent("error"));
		await settle();
	}

	const expectSearch = () => backend.expectOne(`${accountsUrl}/search`);

	const expectLoad = () => backend.expectOne(`${accountsUrl}/credits`);

	const expectCorrection = () =>
		backend.expectOne(`${accountsUrl}/credit-corrections`);

	const readOperationId = ({ request }: TestRequest) =>
		request.headers.get("Murmli-Operation-Id");

	const showAccount = (
		changes: Partial<Account> = {},
		corrections: BookedCreditCorrection[] = [],
	) =>
		answer(expectLoad(), { account: { ...account, ...changes }, corrections });

	function findButton(label: string): HTMLButtonElement {
		const container = findDialog() ?? page;
		const button = Array.from(container.querySelectorAll("button")).find(
			(candidate) =>
				(candidate.getAttribute("aria-label") ?? candidate.textContent) ===
				label,
		);
		if (!button) {
			throw new Error(`There is no button ${label}`);
		}
		return button;
	}

	async function click(label: string): Promise<void> {
		findButton(label).click();
		await settle();
	}

	const findInputs = () =>
		Array.from(page.querySelectorAll<HTMLInputElement>("form input"));

	function type(input: HTMLInputElement, value: string): void {
		input.value = value;
		input.dispatchEvent(new Event("input"));
	}

	async function search(term: string): Promise<void> {
		type(findInputs()[0], term);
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
		type(amountInput, amount);
		type(reasonInput, reason);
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

	const readText = (element: Element) =>
		element.textContent?.replaceAll(/\s+/g, " ").trim();

	const readTexts = (selector: string, container: Element = page) =>
		Array.from(container.querySelectorAll(selector), readText);

	const readAlerts = () => readTexts("[role=alert]");

	const readSummaries = () =>
		Array.from(page.querySelectorAll("app-account-summary"), (summary) =>
			readTexts("p, dd", summary).join(" "),
		);

	const readHistory = () =>
		Array.from(page.querySelectorAll("app-change-history li"), (change) =>
			readTexts("p, dd", change),
		);

	function readDialog() {
		const dialog = findDialog();
		return dialog && readTexts("h2, p, dd", dialog);
	}

	describe("search", () => {
		it("finds accounts and opens the chosen one without a trace in the address", async () => {
			const twin = { ...account, accountId: "id-2", balance: -1234 };
			await search(" Erika ");
			const call = expectSearch();

			expect(call.request.body).toEqual({ term: "Erika" });

			await answer(call, {
				accounts: [account, twin],
				hasMore: false,
			} satisfies AccountSearchResult);

			expect(readTexts("[role=status]")).toEqual(["2 Konten gefunden."]);
			expect(readSummaries()).toEqual([
				`Erika Beispiel ${account.accountId} 01.03.2026 100`,
				"Erika Beispiel id-2 01.03.2026 -1.234",
			]);

			await click("Auswählen: Erika Beispiel, id-2");
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: "id-2" });
			expect(document.activeElement?.textContent).toBe("Gewähltes Konto");

			await answer(load, { account: twin, corrections: [] });

			expect(readSummaries()).toHaveLength(1);
			expect(TestBed.inject(Location).path(true)).toBe("/credits");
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

		it("searches again after the return from an account, its balance may have changed", async () => {
			await search("Erika");
			await answer(expectSearch(), { accounts: [account], hasMore: false });
			await click(`Auswählen: Erika Beispiel, ${account.accountId}`);
			await showAccount();
			await click("Anderes Konto wählen");

			expect(document.activeElement).toBe(findInputs()[0]);
			expect(findInputs()[0].value).toBe("Erika");

			await answer(expectSearch(), {
				accounts: [{ ...account, balance: 7 }],
				hasMore: false,
			});

			expect(readSummaries()[0]).toContain("01.03.2026 7");
		});
	});

	describe("account", () => {
		it("opens the own account directly and lists its corrections", async () => {
			await click("Mein Konto");
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: "own-account" });

			await answer(load, {
				account: { ...account, accountId: "own-account", displayName: null },
				corrections: [
					{ ...correction, amount: -30, authorDisplayName: null },
					correction,
				],
			});

			expect(readSummaries()[0]).toContain("Ohne Anzeigenamen own-account");
			expect(readHistory()).toEqual([
				["03.02.2026, 04:05 Uhr, Gelöschtes Konto", "-30", "Kulanz"],
				["03.02.2026, 04:05 Uhr, Max Muster", "+1.500", "Kulanz"],
			]);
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
			expect(readSummaries()).toHaveLength(1);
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
					accountId: "own-account",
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
			type(findInputs()[2], "100");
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
			expect(readSummaries()[0]).toContain("01.03.2026 1.590");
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
			expect(readSummaries()[0]).toContain("01.03.2026 150");

			await click("Konto neu laden");
			await showAccount({ balance: 150 }, [correction]);

			expect(readAlerts()).toEqual([]);
			expect(readHistory()).toHaveLength(1);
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
			{ isMissing: true, message: "Dieses Konto gibt es nicht mehr." },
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
			await TestBed.inject(Router).navigateByUrl("/");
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
			expect(readSummaries()[0]).toContain("01.03.2026 40");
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

			expect(readSummaries()[0]).toContain("01.03.2026 0");
			expect(readAlerts()).toHaveLength(1);
		});

		it.each([
			[404, "account-not-found"],
			[410, "account-gone"],
		])(
			"loads the account again when it was deleted meanwhile (%i %s)",
			async (status, type) => {
				const message =
					"Dieses Konto gibt es nicht mehr. Seine Credits lassen sich nicht korrigieren.";
				await openOwnAccount();
				await refuse(await sendCredit(), status, type);

				expect(readAlerts()).toEqual([message]);

				await refuse(expectLoad(), status, type);

				expect(readAlerts()).toEqual([message]);
				expect(readSummaries()).toEqual([]);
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
