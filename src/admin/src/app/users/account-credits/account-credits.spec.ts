import type {
	HttpTestingController,
	TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import {
	account,
	accountsUrl,
	credits,
	openAccountPage,
} from "../../../testing/account";
import { createAccessToken, signIn, tokenUrl } from "../../../testing/backend";
import {
	accepts,
	answer,
	click,
	fill,
	findButton,
	findInputs,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { Account, CreditBooking } from "../account";

describe("AccountCredits", () => {
	const booking: CreditBooking = {
		kind: "startingCredits",
		cause: null,
		actionKind: null,
		amount: 100,
		bookedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		isOrderedByOther: false,
		reason: null,
		authorDisplayName: null,
	};
	const correction: CreditBooking = {
		...booking,
		kind: "correction",
		amount: 1500,
		reason: "Kulanz",
		authorDisplayName: "Max Muster",
	};
	const kept = "Es wurde nichts gebucht. Deine Eingabe ist noch da";
	const unanswered =
		"Es ist unklar, ob die Korrektur gebucht wurde. Deine Eingabe ist noch da. Schickst du sie unverändert noch einmal ab, wird sie trotzdem nur einmal gebucht.";
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn();
		page = await openAccountPage(backend, "credits");
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const expectLoad = () => backend.expectOne(`${accountsUrl}/credit-bookings`);

	const expectCorrection = () =>
		backend.expectOne(`${accountsUrl}/credit-corrections`);

	const readOperationId = ({ request }: TestRequest) =>
		request.headers.get("Murmli-Operation-Id");

	const showAccount = (
		changes: Partial<Account> = {},
		bookings: CreditBooking[] = [],
		nextCursor: string | null = null,
	) =>
		answer(expectLoad(), {
			account: { ...account, ...changes },
			bookings,
			nextCursor,
		});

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

	const readBalance = () =>
		readTexts("app-account-credits [data-slot=card-header] p")[0];

	describe("account", () => {
		it("shows the balance and asks only for this account", async () => {
			const load = expectLoad();

			expect(load.request.body).toEqual({
				accountId: account.accountId,
				cursor: null,
			});

			await answer(load, credits);

			expect(readBalance()).toBe("100");
		});

		it("says when somebody else pays for the account, whose bookings are missing here", async () => {
			await showAccount({ isPaidByOther: true });

			expect(page.textContent).toContain(
				"Für dieses Konto bezahlt gerade ein anderes. Dessen Buchungen fehlen hier, auch die für Aktionen dieses Kontos.",
			);
			expect(findButton("Korrigieren")).not.toBeNull();
		});

		it("has no form for an account locked after a refund", async () => {
			await showAccount({ isRefundLocked: true }, [correction]);

			expect(page.querySelector("form")).toBeNull();
			expect(page.textContent).toContain(
				"Dieses Konto ist nach einer Erstattung gesperrt.",
			);
			expect(readHistory()).toHaveLength(1);
		});

		it("offers a retry when the credits cannot be loaded", async () => {
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([
				"Die Credits konnten nicht geladen werden.",
			]);

			findButton("Erneut versuchen").focus();
			await click("Erneut versuchen");

			expect(document.activeElement?.textContent).toBe("Kontostand");

			await showAccount();

			expect(readAlerts()).toEqual([]);
			expect(readBalance()).toBe("100");
		});
	});

	describe("bookings", () => {
		const clickOlder = () => click("Ältere Einträge laden");

		const expectOlder = (cursor: string) => {
			const call = expectLoad();
			expect(call.request.body).toEqual({
				accountId: account.accountId,
				cursor,
			});
			return call;
		};

		const createBookings = (...amounts: number[]) =>
			amounts.map((amount) => ({ ...booking, amount }));

		const readAmounts = () => readHistory().map(([, , amount]) => amount);

		const readOlderButton = () =>
			readTexts("app-credit-bookings button").join();

		it("names every kind, why it was booked and who did it, in the order of the answer", async () => {
			const time = "03.02.2026, 04:05 Uhr";
			const action = "Bereinigen eines rohen Eintrags";
			const actionKind = "refineShoppingListItem";
			await showAccount({}, [
				{ ...correction, amount: -30, authorDisplayName: null },
				correction,
				{ ...booking, kind: "reversal", actionKind, amount: 3 },
				{
					...booking,
					kind: "debit",
					actionKind,
					amount: -3,
					isOrderedByOther: true,
				},
				{ ...booking, kind: "expiry", cause: "date", amount: -7 },
				{ ...booking, kind: "expiry", cause: "subscription", amount: -8 },
				{ ...booking, kind: "expiry", cause: "storeRefund", amount: -9 },
				{ ...booking, kind: "quota", amount: 2000 },
				booking,
			]);

			expect(readHistory()).toEqual([
				[`${time}, Gelöschtes Konto`, "Korrektur", "-30", "Kulanz"],
				[`${time}, Max Muster`, "Korrektur", "+1.500", "Kulanz"],
				[time, "Rückbuchung", "+3", action],
				[
					time,
					"Abbuchung",
					"-3",
					action,
					"Ausgelöst von einem Mitglied der Abo-Teilung",
				],
				[time, "Verfall", "-7", "Verfallsdatum erreicht"],
				[
					time,
					"Verfall",
					"-8",
					"Im Zusammenhang mit einem Abo oder einer Abo-Teilung",
				],
				[time, "Verfall", "-9", "Erstattung durch den Store"],
				[time, "Kontingent", "+2.000"],
				[time, "Startguthaben", "+100"],
			]);
		});

		it("shows the key of whatever it does not know yet", async () => {
			await showAccount({}, [
				{ ...booking, kind: "futureKind" },
				{ ...booking, kind: "expiry", cause: "futureCause" },
				{ ...booking, kind: "debit", actionKind: "futureAction" },
			]);

			expect(readHistory().map((texts) => [texts[1], texts[3]])).toEqual([
				["futureKind", undefined],
				["Verfall", "futureCause"],
				["Abbuchung", "futureAction"],
			]);
		});

		it("says that there is none", async () => {
			await showAccount();

			expect(readTexts("app-credit-bookings li")).toEqual([
				"Bisher keine Buchung.",
			]);
			expect(readOlderButton()).toBe("");
		});

		it("appends the older ones page by page until there are no more and keeps the balance", async () => {
			await showAccount({}, createBookings(4, 3), "first");
			findButton("Ältere Einträge laden").focus();
			await clickOlder();
			await clickOlder();

			expect(readTexts("app-credit-bookings [role=status]")).toEqual([
				"Ältere Einträge werden geladen.",
			]);

			await answer(expectOlder("first"), {
				account: { ...account, balance: 5 },
				bookings: createBookings(2),
				nextCursor: "second",
			});

			expect(readAmounts()).toEqual(["+4", "+3", "+2"]);
			expect(readBalance()).toBe("100");
			expect(document.activeElement).toBe(findButton("Ältere Einträge laden"));

			await clickOlder();
			await answer(expectOlder("second"), {
				...credits,
				bookings: createBookings(1),
			});

			expect(readAmounts()).toEqual(["+4", "+3", "+2", "+1"]);
			expect(readOlderButton()).toBe("");
			expect(document.activeElement?.tagName).toBe("OL");
		});

		it("keeps the list when the older ones cannot be loaded and tries again", async () => {
			await showAccount({}, createBookings(2), "first");
			await clickOlder();
			await refuse(expectOlder("first"), 503);

			expect(readAlerts()).toEqual([
				"Die älteren Einträge konnten nicht geladen werden.",
			]);
			expect(readAmounts()).toEqual(["+2"]);

			await clickOlder();

			expect(readAlerts()).toEqual([]);

			await answer(expectOlder("first"), {
				...credits,
				bookings: createBookings(1),
			});

			expect(readAmounts()).toEqual(["+2", "+1"]);
		});

		it("starts again with the newest after a correction, whatever older ones were on their way", async () => {
			await showAccount({}, createBookings(2), "first");
			await submit("Gutschrift", "1500", "Kulanz");
			await showAccount({}, createBookings(2), "first");
			await click("Gutschreiben");
			await clickOlder();
			const older = expectOlder("first");
			await answer(expectCorrection(), { ...account, balance: 1600 });
			await answer(older, {
				...credits,
				bookings: createBookings(1),
			});

			expect(readAmounts()).toEqual(["+2", "+1"]);

			await showAccount(
				{ balance: 1600 },
				[correction, ...createBookings(2)],
				"second",
			);

			expect(readAmounts()).toEqual(["+1.500", "+2"]);

			await clickOlder();
			await answer(expectOlder("second"), {
				...credits,
				bookings: createBookings(1),
			});

			expect(readAmounts()).toEqual(["+1.500", "+2", "+1"]);
		});

		it("loads the older ones of the new list when they are asked for while it loads, and only once", async () => {
			await showAccount({}, createBookings(2), "first");
			await submit("Gutschrift", "50", "Kulanz");
			await clickOlder();
			await clickOlder();
			await showAccount({}, createBookings(3, 2), "second");
			await answer(expectOlder("second"), {
				...credits,
				bookings: createBookings(1),
				nextCursor: "third",
			});

			expect(readAmounts()).toEqual(["+3", "+2", "+1"]);
		});

		it.each([
			[404, "account-not-found"],
			[410, "account-gone"],
		])(
			"shows only that there is no account any more when loading older ones finds out (%i %s)",
			async (status, type) => {
				await showAccount({}, createBookings(2), "first");
				await clickOlder();
				await refuse(expectOlder("first"), status, type);

				expect(readAlerts()).toHaveLength(1);
				expect(page.querySelector("app-account-credits")).toBeNull();
			},
		);
	});

	describe("correction", () => {
		it.each([
			["Gutschrift", "Credits gutschreiben?", "Gutschreiben", 1500, "1.600"],
			["Abzug", "Credits abziehen?", "Abziehen", -100, "0"],
		] as const)(
			"asks before it books and shows the current balance before and after: %s",
			async (direction, heading, confirmLabel, amount, balanceAfter) => {
				const entry = amount === 1500 ? "1.500" : "100";
				await showAccount({ balance: 5000 });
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
					accountId: account.accountId,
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
			await showAccount();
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
			await showAccount();
			await answer(await sendCredit("1500"), { ...account, balance: 1590 });

			expect(readTexts("[role=status]")).toEqual([
				"Die Korrektur ist gebucht, der Kontostand beträgt jetzt 1.590.",
			]);
			expect(readBalance()).toBe("1.590");
			expect(readEntry()).toEqual([false, false, "", ""]);

			await showAccount({ balance: 1590 }, [correction]);

			expect(readHistory()).toEqual([
				["03.02.2026, 04:05 Uhr, Max Muster", "Korrektur", "+1.500", "Kulanz"],
			]);
			expect(readAlerts()).toEqual([]);
		});

		it("keeps the balance of the answer when the account cannot be loaded again", async () => {
			await showAccount();
			await answer(await sendCredit(), { ...account, balance: 150 });
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([
				"Die Credits konnten nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.",
			]);
			expect(readBalance()).toBe("150");

			await click("Credits neu laden");
			await showAccount({ balance: 150 }, [correction]);

			expect(readAlerts()).toEqual([]);
			expect(readHistory()).toHaveLength(1);
		});

		it("says that it loads the account again, sends nothing twice and reports another failure", async () => {
			const booked =
				"Die Korrektur ist gebucht, der Kontostand beträgt jetzt 150.";
			await showAccount();
			await answer(await sendCredit(), { ...account, balance: 150 });

			expect(readTexts("[role=status]")).toEqual([booked]);

			await refuse(expectLoad(), 503);
			const button = findButton("Credits neu laden");
			button.focus();
			await click("Credits neu laden");
			await click("Credits neu laden");

			expect(readTexts("[role=status]")).toEqual([
				"Die Credits werden neu geladen.",
				booked,
			]);
			expect(readAlerts()).toEqual([]);

			await refuse(expectLoad(), 503);

			expect(readTexts("[role=status]")).toEqual([booked]);
			expect(readAlerts()).toEqual([
				"Die Credits konnten nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.",
			]);
			expect(document.activeElement).toBe(button);

			await click("Credits neu laden");
			await showAccount({ balance: 150 }, [correction]);

			expect(document.activeElement?.textContent).toBe("Kontostand");
		});

		it("explains every missing entry and focuses the first", async () => {
			await showAccount();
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
				await showAccount();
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
			await showAccount();

			expect(accepts(findInputs()[2], ",")).toBe(false);
		});

		it("explains amount and reason as soon as they are invalid, a missing direction only after the submit, and withdraws the messages once they are valid", async () => {
			await showAccount();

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
			await showAccount();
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
			await showAccount();
			await submit("Abzug", "101", "Kulanz");

			expect(readLocks()).toEqual([true, true, true, true]);

			await showAccount({ balance: 200 });

			expect(readLocks()).toEqual([false, false, false, false]);

			await click("Abziehen");
			await click("Korrigieren");

			expect(readLocks()).toEqual([true, true, true, true]);

			await loseAnswer(expectCorrection());

			expect(readLocks()).toEqual([false, false, false, false]);

			await showAccount();
		});

		it("does not refuse a deduction when the current balance cannot be loaded", async () => {
			await showAccount();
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
				message: "Zu dieser Konto-ID gibt es kein Konto.",
			},
			{
				isMissing: false,
				message: "Dieses Konto ist nach einer Erstattung gesperrt.",
			},
		])(
			"asks nothing when the check of the balance finds out: $message",
			async ({ isMissing, message }) => {
				await showAccount();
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
			await showAccount();
			await submit("Abzug", "10", "Kulanz");
			await TestBed.inject(Router).navigateByUrl("/irgendwas");
			await settle();
			await showAccount();

			expect(document.querySelector(".cdk-overlay-backdrop")).toBeNull();
		});

		it("takes the current balance from the refusal and keeps the entry", async () => {
			await showAccount();
			await refuse(
				await send("Abzug", "60", "Kulanz"),
				409,
				"credit-balance-insufficient",
				{ balance: 40 },
			);

			expect(readAlerts()).toEqual([
				`Der Kontostand reicht für diesen Abzug nicht, er beträgt 40. ${kept}.`,
			]);
			expect(readBalance()).toBe("40");
			expect(readEntry()).toEqual([false, true, "60", "Kulanz"]);
		});

		it("loads the account again when it was locked meanwhile", async () => {
			await showAccount();
			await refuse(await sendCredit(), 409, "credit-balance-locked");

			expect(readAlerts()).toEqual([
				"Das Konto ist inzwischen nach einer Erstattung gesperrt. Es wurde nichts gebucht.",
			]);
			expect(page.querySelector("form")).toBeNull();

			await showAccount({ balance: 0, isRefundLocked: true });

			expect(readBalance()).toBe("0");
			expect(readAlerts()).toHaveLength(1);
		});

		it.each([
			[404, "account-not-found"],
			[410, "account-gone"],
		])(
			"shows only that there is no account any more when it was deleted meanwhile (%i %s)",
			async (status, type) => {
				const message =
					"Zu dieser Konto-ID gibt es kein Konto. Ein Konto entsteht erst mit der ersten Anmeldung. Vielleicht wurde es auch gelöscht.";
				await showAccount();
				await refuse(await sendCredit(), status, type);

				expect(readAlerts()).toEqual([message]);

				expect(readTexts("nav a")).toEqual([]);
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
				await showAccount();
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
			await showAccount();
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
			await showAccount();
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
				await showAccount();
				const first = await loseFirst();
				const second = await send(direction, amount, reason);

				expect(readOperationId(second)).not.toBe(first);

				await loseAnswer(second);
				await showAccount();
			},
		);

		it("is new after a refusal", async () => {
			await showAccount();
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
				await showAccount();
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
			await showAccount();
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
