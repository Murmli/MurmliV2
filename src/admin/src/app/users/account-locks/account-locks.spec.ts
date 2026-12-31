import type {
	HttpTestingController,
	TestRequest,
} from "@angular/common/http/testing";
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
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type {
	Account,
	AccountLockChange,
	AccountLockDetails,
} from "../account";

describe("AccountLocks", () => {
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
	const locked: AccountLockChange = {
		isLocked: true,
		reason: "Tests mit Skripten",
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: "Max Muster",
	};
	const lifted: AccountLockChange = {
		isLocked: false,
		reason: "Geklärt",
		changedAt: new Date(2026, 1, 4, 5, 6).getTime(),
		changedBy: null,
	};
	const withoutLock: AccountLockDetails = { isLocked: false, changes: [] };
	const withLock: AccountLockDetails = { isLocked: true, changes: [locked] };
	const withLiftedLock: AccountLockDetails = {
		isLocked: false,
		changes: [lifted, locked],
	};
	const isLocked = "Die KI ist für dieses Konto gesperrt.";
	const isNotLocked = "Die KI ist für dieses Konto nicht gesperrt.";
	const wasLocked = "Die Sperre wurde gesetzt.";
	const wasLifted = "Die Sperre wurde aufgehoben.";
	const failed =
		"Das Speichern ist fehlgeschlagen. Deine Begründung ist noch da, bitte versuche es erneut.";
	const conflict =
		"Die Sperre wurde inzwischen geändert. Hier steht der aktuelle Stand, es wurde nichts gespeichert. Deine Begründung ist noch da, entscheide neu.";
	const unknown =
		"Es ist unklar, ob die Änderung gespeichert wurde. Lade den Stand neu, bevor du es noch einmal versuchst.";
	const reload = "Stand neu laden";
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn(ownAccountId);
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const expectLoad = () => backend.expectOne(`${accountsUrl}/ai-lock`);

	const expectChange = () =>
		backend.expectOne(`${accountsUrl}/ai-lock-changes`);

	/** Until the answer with the lock. */
	async function open(changes: Partial<Account> = {}): Promise<void> {
		const shown = { ...account, ...changes };
		const harness = await RouterTestingHarness.create(
			`/user/${shown.accountId}/sperren`,
		);
		page = harness.fixture.nativeElement;
		await settle();
		await answer(backend.expectOne(`${accountsUrl}/search`), {
			accounts: [shown],
			hasMore: false,
		});
	}

	async function show(details: AccountLockDetails): Promise<void> {
		await open();
		await answer(expectLoad(), details);
	}

	const findReason = () => {
		const input = page.querySelector("input");
		if (!input) {
			throw new Error("There is no field for the reason");
		}
		return input;
	};

	async function enter(reason: string): Promise<void> {
		fill(findReason(), reason);
		await settle();
	}

	/** Until the answer to the change. */
	async function lock(): Promise<TestRequest> {
		await show(withoutLock);
		await enter(locked.reason);
		await click("KI sperren");
		await click("Sperren");
		return expectChange();
	}

	/** Until the answer to the change. */
	async function lift(): Promise<TestRequest> {
		await show(withLock);
		await enter(lifted.reason);
		await click("Sperre aufheben");
		await click("Aufheben");
		return expectChange();
	}

	const readState = () => readTexts("app-account-lock p")[0];

	const readButtons = () => readTexts("app-account-locks button");

	it("shows the lock with its history and asks only for this account", async () => {
		await open();
		const load = expectLoad();

		expect(load.request.body).toEqual({ accountId: account.accountId });

		await answer(load, withLiftedLock);

		expect(readState()).toBe(isNotLocked);
		expect(readHistory()).toEqual([
			["04.02.2026, 05:06 Uhr, Gelöschtes Konto", "Aufgehoben", "Geklärt"],
			["03.02.2026, 04:05 Uhr, Max Muster", "Gesperrt", "Tests mit Skripten"],
		]);
	});

	it.each([
		{
			before: withoutLock,
			after: withLock,
			label: "KI sperren",
			heading: "KI sperren?",
			confirmLabel: "Sperren",
			effect:
				"Für dieses Konto startet kein neuer Auftrag an die KI, ein laufender endet noch. Seine Einträge bleiben, wie sie eingegeben wurden, auch die jetzt wartenden. Alles andere geht weiter: anmelden, Listen führen und teilen, das Konto löschen.",
			state: isLocked,
			outcome: wasLocked,
			next: "Sperre aufheben",
		},
		{
			before: withLock,
			after: withLiftedLock,
			label: "Sperre aufheben",
			heading: "Sperre der KI aufheben?",
			confirmLabel: "Aufheben",
			effect:
				"Die KI gilt danach wieder für neue Einträge. Nachgeholt wird nichts.",
			state: isNotLocked,
			outcome: wasLifted,
			next: "KI sperren",
		},
	])(
		"asks before it saves, then shows the new state and history: $label",
		async ({
			before,
			after,
			label,
			heading,
			confirmLabel,
			effect,
			state,
			outcome,
			next,
		}) => {
			const { reason } = after.changes[0];
			await show(before);
			await enter(` ${reason} `);
			await click(label);

			expect(readDialog()).toEqual([
				heading,
				"Erika Beispiel",
				account.accountId,
				reason,
				effect,
			]);

			await click("Abbrechen");

			expect(findReason().value).toBe(` ${reason} `);

			await click(label);
			await click(confirmLabel);
			const call = expectChange();

			expect(call.request.body).toEqual({
				accountId: account.accountId,
				isLocked: after.isLocked,
				reason,
			});

			await answer(call, after);
			await answer(expectLoad(), after);

			expect(readState()).toBe(state);
			expect(readHistory()).toHaveLength(after.changes.length);
			expect(readTexts("[role=status]")).toEqual([outcome]);
			expect(readButtons()).toEqual([next]);
			expect(findReason().value).toBe("");
			expect(readAlerts()).toEqual([]);
		},
	);

	it.each([
		{ details: withoutLock, label: "KI sperren" },
		{ details: withLock, label: "Sperre aufheben" },
	])("needs a reason: $label", async ({ details, label }) => {
		await show(details);
		await click(label);

		expect(readDialog()).toBeNull();
		expect(readAlerts()).toEqual(["Gib eine Begründung ein."]);
		expect(document.activeElement).toBe(findReason());

		await enter("x".repeat(201));
		await click(label);

		expect(readDialog()).toBeNull();
		expect(readAlerts()).toEqual([
			"Die Begründung darf höchstens 200 Zeichen haben.",
		]);

		await enter("x".repeat(200));
		await click(label);

		expect(readDialog()).not.toBeNull();
	});

	it("says who can see the reason", async () => {
		await show(withoutLock);

		expect(readTexts("app-reason-field p")).toEqual([
			"In der App sieht die Person sie nie, sie steht nur hier im Admin-Bereich.",
		]);
	});

	it.each([withoutLock, withLock])(
		"offers no change for the own account and says why, locked: $isLocked",
		async (details) => {
			await open({ accountId: ownAccountId });
			await answer(expectLoad(), details);

			expect(readTexts("app-account-lock p").slice(0, 2)).toEqual([
				details.isLocked ? isLocked : isNotLocked,
				"Die KI des eigenen Kontos kannst du weder sperren noch freigeben. So hebt niemand eine Sperre bei sich selbst auf.",
			]);
			expect(page.querySelector("form")).toBeNull();
			expect(readButtons()).toEqual([]);
		},
	);

	it("sends nothing twice", async () => {
		const call = await lock();
		await click("KI sperren");

		expect(readDialog()).toBeNull();
		expect(findReason().readOnly).toBe(true);
		expect(readTexts("[role=status]")).toEqual([
			"Die Änderung wird gespeichert.",
		]);

		await answer(call, withLock);
		await answer(expectLoad(), withLock);
	});

	it("overwrites no change made in the meantime, shows it, keeps the reason and lets the person decide anew", async () => {
		await refuse(await lock(), 409, "ai-lock-changed");
		await answer(expectLoad(), withLock);

		expect(readAlerts()).toEqual([conflict]);
		expect(readState()).toBe(isLocked);
		expect(readHistory()).toHaveLength(1);
		expect(readButtons()).toEqual(["Sperre aufheben"]);
		expect(findReason().value).toBe(locked.reason);
	});

	it("keeps the reason when saving fails", async () => {
		await refuse(await lock(), 503, "service-unavailable");
		await answer(expectLoad(), withoutLock);

		expect(readAlerts()).toEqual([failed]);
		expect(readButtons()).toEqual(["KI sperren"]);
		expect(findReason().value).toBe(locked.reason);
	});

	it.each([
		{
			outcome: "saved",
			finish: (call: TestRequest) => answer(call, withLock),
			alert:
				"Die Sperre konnte nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.",
			outcomes: [wasLocked],
			alertsOnceLoaded: [],
			outcomesOnceLoaded: [wasLocked],
			reason: "",
		},
		{
			outcome: "refused",
			finish: (call: TestRequest) => refuse(call, 409, "ai-lock-changed"),
			alert:
				"Die Sperre wurde inzwischen geändert, der aktuelle Stand konnte aber nicht geladen werden. Es wurde nichts gespeichert.",
			outcomes: [],
			alertsOnceLoaded: [conflict],
			outcomesOnceLoaded: [],
			reason: locked.reason,
		},
		{
			outcome: "maybe saved",
			finish: loseAnswer,
			alert: unknown,
			outcomes: [],
			alertsOnceLoaded: [],
			outcomesOnceLoaded: [wasLocked],
			reason: "",
		},
	])(
		"offers only to load again until that succeeds after a change that was $outcome",
		async ({
			finish,
			alert,
			outcomes,
			alertsOnceLoaded,
			outcomesOnceLoaded,
			reason,
		}) => {
			await finish(await lock());
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([alert]);
			expect(readTexts("[role=status]")).toEqual(outcomes);
			expect(readButtons()).toEqual([reload]);
			expect(document.activeElement?.textContent).toBe("KI");

			findButton(reload).focus();
			await click(reload);
			await answer(expectLoad(), withLock);

			expect(readAlerts()).toEqual(alertsOnceLoaded);
			expect(readTexts("[role=status]")).toEqual(outcomesOnceLoaded);
			expect(readState()).toBe(isLocked);
			expect(readButtons()).toEqual(["Sperre aufheben"]);
			expect(findReason().value).toBe(reason);
			expect(document.activeElement?.textContent).toBe("KI");
		},
	);

	it.each([
		{
			change: "lock that was not stored",
			send: lock,
			stored: withoutLock,
			alerts: [failed],
			outcomes: [],
			reason: locked.reason,
		},
		{
			change: "lift that was not stored",
			send: lift,
			stored: withLock,
			alerts: [failed],
			outcomes: [],
			reason: lifted.reason,
		},
		{
			change: "lift that was stored",
			send: lift,
			stored: withLiftedLock,
			alerts: [],
			outcomes: [wasLifted],
			reason: "",
		},
	])(
		"says as soon as the lock is loaded how a change with an unknown outcome ended: $change",
		async ({ send, stored, alerts, outcomes, reason }) => {
			await loseAnswer(await send());
			await refuse(expectLoad(), 503);
			await click(reload);
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([unknown]);

			await click(reload);
			await answer(expectLoad(), stored);

			expect(readAlerts()).toEqual(alerts);
			expect(readTexts("[role=status]")).toEqual(outcomes);
			expect(findReason().value).toBe(reason);
		},
	);

	it("offers a retry when the lock cannot be loaded", async () => {
		await open();
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual(["Die Sperre konnte nicht geladen werden."]);
		expect(readButtons()).toEqual(["Erneut versuchen"]);

		await click("Erneut versuchen");
		await answer(expectLoad(), withLock);

		expect(readAlerts()).toEqual([]);
		expect(readState()).toBe(isLocked);
	});

	it.each([
		{ details: withLock, state: isLocked, isRefundLocked: true },
		{ details: withLock, state: isLocked, isRefundLocked: false },
		{ details: withoutLock, state: isNotLocked, isRefundLocked: true },
	])(
		"tells a lock by hand from the one after a refund: $details.isLocked, $isRefundLocked",
		async ({ details, state, isRefundLocked }) => {
			await open({ isRefundLocked });
			await answer(expectLoad(), details);

			expect(readState()).toBe(state);
			expect(readTexts("app-account-locks > section p")).toEqual(
				isRefundLocked
					? [
							"Unabhängig von einer Sperre von Hand ist dieses Konto nach einer Erstattung gesperrt. Diese Sperre lässt sich hier nicht aufheben.",
						]
					: [],
			);
			expect(readButtons()).toHaveLength(1);
		},
	);
});
