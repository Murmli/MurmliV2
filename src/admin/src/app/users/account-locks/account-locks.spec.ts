import { Location } from "@angular/common";
import type {
	HttpTestingController,
	TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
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
	WholeAccountLockDetails,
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
		isLocked: false,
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
	const aiLock = {
		heading: "KI",
		path: "ai-lock",
		conflictType: "ai-lock-changed",
		toAnswer: (details: AccountLockDetails): AccountLockDetails => details,
		isLocked: "Die KI ist für dieses Konto gesperrt.",
		isNotLocked: "Die KI ist für dieses Konto nicht gesperrt.",
		lockLabel: "KI sperren",
		lockEffects: [
			"Für dieses Konto startet kein neuer Auftrag an die KI, ein laufender endet noch. Seine Einträge bleiben, wie sie eingegeben wurden, auch die jetzt wartenden. Alles andere geht weiter: anmelden, Listen führen und teilen, das Konto löschen.",
		],
		liftLabel: "Sperre der KI aufheben",
		liftEffects: [
			"Die KI gilt danach wieder für neue Einträge. Nachgeholt wird nichts.",
		],
		ownAccount:
			"Die KI des eigenen Kontos kannst du weder sperren noch freigeben. So hebt niemand eine Sperre bei sich selbst auf.",
	};
	const accountLock = {
		heading: "Ganzes Konto",
		path: "lock",
		conflictType: "account-lock-changed",
		toAnswer: (details: AccountLockDetails): WholeAccountLockDetails => ({
			...details,
			hasAdminRole: false,
		}),
		isLocked: "Dieses Konto ist gesperrt, auch für die KI.",
		isNotLocked: "Dieses Konto ist nicht gesperrt.",
		lockLabel: "Konto sperren",
		lockEffects: [
			"Das Konto kann danach nur noch lesen, auch in geteilten Listen. Es startet kein neuer Auftrag an die KI, ein laufender endet noch.",
			"Weiter möglich sind: anmelden, eine Liste verlassen, die eigene Liste löschen, ein Mitglied entfernen, eine Einladung widerrufen, das Teilen beenden, den Besitz abgeben, Angebote und Beitritte zurückziehen oder ablehnen, die Abo-Teilung verlassen und das Konto löschen. Andere Mitglieder nutzen geteilte Listen weiter.",
		],
		liftLabel: "Sperre des Kontos aufheben",
		liftEffects: [
			"Das Konto kann danach wieder alles, was es ohne Sperre darf. Was der Server inzwischen abgelehnt hat, bleibt abgelehnt, und für die KI wird nichts nachgeholt. Gilt daneben eine Sperre der KI oder nach einer Erstattung, bleibt sie bestehen.",
		],
		ownAccount:
			"Das eigene Konto kannst du weder sperren noch freigeben. So hebt niemand eine Sperre bei sich selbst auf.",
	};
	type Lock = typeof aiLock | typeof accountLock;
	const wasLocked = "Die Sperre wurde gesetzt.";
	const wasLifted = "Die Sperre wurde aufgehoben.";
	const failed =
		"Das Speichern ist fehlgeschlagen. Deine Begründung ist noch da, bitte versuche es erneut.";
	const conflict =
		"Das Konto wurde inzwischen geändert. Hier steht der aktuelle Stand, es wurde nichts gespeichert. Deine Begründung ist noch da, entscheide neu.";
	const conflictNotLoaded =
		"Das Konto wurde inzwischen geändert, der aktuelle Stand konnte aber nicht geladen werden. Es wurde nichts gespeichert.";
	const unknown =
		"Es ist unklar, ob die Änderung gespeichert wurde. Lade den Stand neu, bevor du es noch einmal versuchst.";
	const isAccountLocked = "Dieses Konto ist gesperrt und kann nur noch lesen.";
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

	const expectLoad = ({ path }: Lock) =>
		backend.expectOne(`${accountsUrl}/${path}`);

	const expectChange = ({ path }: Lock) =>
		backend.expectOne(`${accountsUrl}/${path}-changes`);

	/** Until the answers with the locks. */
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

	async function show(
		ai: AccountLockDetails,
		whole: WholeAccountLockDetails,
	): Promise<void> {
		await open();
		await answer(expectLoad(aiLock), ai);
		await answer(expectLoad(accountLock), whole);
	}

	function findSection({ heading }: Lock): Element {
		const section = Array.from(page.querySelectorAll("app-account-lock")).find(
			(candidate) => readTexts("h2", candidate)[0] === heading,
		);
		if (!section) {
			throw new Error(`There is no section ${heading}`);
		}
		return section;
	}

	function findReason(lock: Lock): HTMLInputElement {
		const input = findSection(lock).querySelector("input");
		if (!input) {
			throw new Error("There is no field for the reason");
		}
		return input;
	}

	async function enter(lock: Lock, reason: string): Promise<void> {
		fill(findReason(lock), reason);
		await settle();
	}

	const readState = (lock: Lock) => readTexts("p", findSection(lock))[0];

	const readButtons = (lock: Lock) => readTexts("button", findSection(lock));

	const readBanner = () => readTexts("app-account-page > section .warning-box");

	describe.each([
		{ lock: aiLock, other: accountLock },
		{ lock: accountLock, other: aiLock },
	])("$lock.heading", ({ lock, other }) => {
		const reload = `Stand neu laden: ${lock.heading}`;

		const answerWith = (call: TestRequest, details: AccountLockDetails) =>
			answer(call, lock.toAnswer(details));

		/** Until the answer with this lock, the other one is not set. */
		async function openLock(changes: Partial<Account> = {}): Promise<void> {
			await open(changes);
			await answer(expectLoad(other), other.toAnswer(withoutLock));
		}

		async function showLock(details: AccountLockDetails): Promise<void> {
			await openLock();
			await answerWith(expectLoad(lock), details);
		}

		/** Until the answer to the change. */
		async function set(): Promise<TestRequest> {
			await showLock(withoutLock);
			await enter(lock, locked.reason);
			await click(lock.lockLabel);
			await click("Sperren");
			return expectChange(lock);
		}

		/** Until the answer to the change. */
		async function lift(): Promise<TestRequest> {
			await showLock(withLock);
			await enter(lock, lifted.reason);
			await click(lock.liftLabel);
			await click("Aufheben");
			return expectChange(lock);
		}

		it("shows the lock with its history and asks only for this account", async () => {
			await openLock();
			const load = expectLoad(lock);

			expect(load.request.body).toEqual({ accountId: account.accountId });

			await answerWith(load, withLiftedLock);

			expect(readState(lock)).toBe(lock.isNotLocked);
			expect(readHistory(findSection(lock))).toEqual([
				["04.02.2026, 05:06 Uhr, Gelöschtes Konto", "Aufgehoben", "Geklärt"],
				["03.02.2026, 04:05 Uhr, Max Muster", "Gesperrt", "Tests mit Skripten"],
			]);
		});

		it.each([
			{
				before: withoutLock,
				after: withLock,
				label: lock.lockLabel,
				confirmLabel: "Sperren",
				effects: lock.lockEffects,
				state: lock.isLocked,
				outcome: wasLocked,
				next: lock.liftLabel,
			},
			{
				before: withLock,
				after: withLiftedLock,
				label: lock.liftLabel,
				confirmLabel: "Aufheben",
				effects: lock.liftEffects,
				state: lock.isNotLocked,
				outcome: wasLifted,
				next: lock.lockLabel,
			},
		])(
			"asks before it saves, then shows the new state and history: $label",
			async ({
				before,
				after,
				label,
				confirmLabel,
				effects,
				state,
				outcome,
				next,
			}) => {
				const { reason } = after.changes[0];
				await showLock(before);
				await enter(lock, ` ${reason} `);
				await click(label);

				expect(readDialog()).toEqual([
					`${label}?`,
					"Erika Beispiel",
					account.accountId,
					reason,
					...effects,
				]);

				await click("Abbrechen");

				expect(findReason(lock).value).toBe(` ${reason} `);

				await click(label);
				await click(confirmLabel);
				const call = expectChange(lock);

				expect(call.request.body).toEqual({
					accountId: account.accountId,
					isLocked: after.isLocked,
					reason,
				});

				await answerWith(call, after);
				await answerWith(expectLoad(lock), after);

				expect(readState(lock)).toBe(state);
				expect(readHistory(findSection(lock))).toHaveLength(
					after.changes.length,
				);
				expect(readTexts("[role=status]")).toEqual([outcome]);
				expect(readButtons(lock)).toEqual([next]);
				expect(findReason(lock).value).toBe("");
				expect(readAlerts()).toEqual([]);
			},
		);

		it("leaves the other lock and its reason as they are", async () => {
			await open();
			await answer(expectLoad(other), other.toAnswer(withLock));
			await answerWith(expectLoad(lock), withLock);
			await enter(other, "Bleibt stehen");
			await enter(lock, lifted.reason);
			await click(lock.liftLabel);
			await click("Aufheben");
			await answerWith(expectChange(lock), withLiftedLock);
			await answerWith(expectLoad(lock), withLiftedLock);

			expect(readButtons(lock)).toEqual([lock.lockLabel]);
			expect(readState(other)).toBe(other.isLocked);
			expect(readButtons(other)).toEqual([other.liftLabel]);
			expect(findReason(other).value).toBe("Bleibt stehen");
		});

		it.each([
			{ details: withoutLock, label: lock.lockLabel },
			{ details: withLock, label: lock.liftLabel },
		])("needs a reason: $label", async ({ details, label }) => {
			await showLock(details);
			await click(label);

			expect(readDialog()).toBeNull();
			expect(readAlerts()).toEqual(["Gib eine Begründung ein."]);
			expect(document.activeElement).toBe(findReason(lock));

			await enter(lock, "x".repeat(201));
			await click(label);

			expect(readDialog()).toBeNull();
			expect(readAlerts()).toEqual([
				"Die Begründung darf höchstens 200 Zeichen haben.",
			]);

			await enter(lock, "x".repeat(200));
			await click(label);

			expect(readDialog()).not.toBeNull();
		});

		it("says who can see the reason", async () => {
			await showLock(withoutLock);

			expect(readTexts("app-reason-field p", findSection(lock))).toEqual([
				"In der App sieht die Person sie nie, sie steht nur hier im Admin-Bereich.",
			]);
		});

		it.each([withoutLock, withLock])(
			"offers no change for the own account and says why, locked: $isLocked",
			async (details) => {
				await openLock({ accountId: ownAccountId });
				await answerWith(expectLoad(lock), details);

				expect(readTexts("p", findSection(lock)).slice(0, 2)).toEqual([
					details.isLocked ? lock.isLocked : lock.isNotLocked,
					lock.ownAccount,
				]);
				expect(page.querySelector("form")).toBeNull();
				expect(readButtons(lock)).toEqual([]);
			},
		);

		it("sends nothing twice", async () => {
			const call = await set();
			await click(lock.lockLabel);

			expect(readDialog()).toBeNull();
			expect(findReason(lock).readOnly).toBe(true);
			expect(readTexts("[role=status]")).toEqual([
				"Die Änderung wird gespeichert.",
			]);

			await answerWith(call, withLock);
			await answerWith(expectLoad(lock), withLock);
		});

		it("overwrites no change made in the meantime, shows it, keeps the reason and lets the person decide anew", async () => {
			await refuse(await set(), 409, lock.conflictType);
			await answerWith(expectLoad(lock), withLock);

			expect(readAlerts()).toEqual([conflict]);
			expect(readState(lock)).toBe(lock.isLocked);
			expect(readHistory(findSection(lock))).toHaveLength(1);
			expect(readButtons(lock)).toEqual([lock.liftLabel]);
			expect(findReason(lock).value).toBe(locked.reason);
		});

		it("keeps the reason when saving fails", async () => {
			await refuse(await set(), 503, "service-unavailable");
			await answerWith(expectLoad(lock), withoutLock);

			expect(readAlerts()).toEqual([failed]);
			expect(readButtons(lock)).toEqual([lock.lockLabel]);
			expect(findReason(lock).value).toBe(locked.reason);
		});

		it.each([
			{
				outcome: "saved",
				finish: (call: TestRequest) => answerWith(call, withLock),
				alert:
					"Die Sperre konnte nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.",
				outcomes: [wasLocked],
				alertsOnceLoaded: [],
				outcomesOnceLoaded: [wasLocked],
				reason: "",
			},
			{
				outcome: "refused",
				finish: (call: TestRequest) => refuse(call, 409, lock.conflictType),
				alert: conflictNotLoaded,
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
				await finish(await set());
				await refuse(expectLoad(lock), 503);

				expect(readAlerts()).toEqual([alert]);
				expect(readTexts("[role=status]")).toEqual(outcomes);
				expect(readButtons(lock)).toEqual(["Stand neu laden"]);
				expect(document.activeElement?.textContent).toBe(lock.heading);

				findButton(reload).focus();
				await click(reload);
				await answerWith(expectLoad(lock), withLock);

				expect(readAlerts()).toEqual(alertsOnceLoaded);
				expect(readTexts("[role=status]")).toEqual(outcomesOnceLoaded);
				expect(readState(lock)).toBe(lock.isLocked);
				expect(readButtons(lock)).toEqual([lock.liftLabel]);
				expect(findReason(lock).value).toBe(reason);
				expect(document.activeElement?.textContent).toBe(lock.heading);
			},
		);

		it.each([
			{
				change: "lock that was not stored",
				send: set,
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
				await refuse(expectLoad(lock), 503);
				await click(reload);
				await refuse(expectLoad(lock), 503);

				expect(readAlerts()).toEqual([unknown]);

				await click(reload);
				await answerWith(expectLoad(lock), stored);

				expect(readAlerts()).toEqual(alerts);
				expect(readTexts("[role=status]")).toEqual(outcomes);
				expect(findReason(lock).value).toBe(reason);
			},
		);

		it("offers a retry when the lock cannot be loaded", async () => {
			await openLock();
			await refuse(expectLoad(lock), 503);

			expect(readAlerts()).toEqual(["Die Sperre konnte nicht geladen werden."]);
			expect(readButtons(lock)).toEqual(["Erneut versuchen"]);

			await click(`Erneut versuchen: ${lock.heading}`);
			await answerWith(expectLoad(lock), withLock);

			expect(readAlerts()).toEqual([]);
			expect(readState(lock)).toBe(lock.isLocked);
		});

		it.each([
			{ details: withLock, state: lock.isLocked, isRefundLocked: true },
			{ details: withLock, state: lock.isLocked, isRefundLocked: false },
			{ details: withoutLock, state: lock.isNotLocked, isRefundLocked: true },
		])(
			"tells a lock by hand from the one after a refund: $details.isLocked, $isRefundLocked",
			async ({ details, state, isRefundLocked }) => {
				await openLock({ isRefundLocked });
				await answerWith(expectLoad(lock), details);

				expect(readState(lock)).toBe(state);
				expect(readTexts("app-account-locks > section p")).toEqual(
					isRefundLocked
						? [
								"Unabhängig von einer Sperre von Hand ist dieses Konto nach einer Erstattung gesperrt. Diese Sperre lässt sich hier nicht aufheben.",
							]
						: [],
				);
				expect(readButtons(lock)).toHaveLength(1);
			},
		);
	});

	it.each([
		{
			details: withoutLock,
			state:
				"Die KI hat keine eigene Sperre, ist aber mit dem ganzen Konto gesperrt.",
			label: aiLock.lockLabel,
			effect:
				"Für dieses Konto startet kein neuer Auftrag an die KI, ein laufender endet noch. Seine Einträge bleiben, wie sie eingegeben wurden, auch die jetzt wartenden. Die Sperre des ganzen Kontos bleibt bestehen.",
		},
		{
			details: withLock,
			state: aiLock.isLocked,
			label: aiLock.liftLabel,
			effect:
				"Solange das ganze Konto gesperrt ist, startet trotzdem kein Auftrag an die KI. Danach gilt sie wieder für neue Einträge. Nachgeholt wird nichts.",
		},
	])(
		"promises for the AI nothing that the lock of the whole account prevents: $label",
		async ({ details, state, label, effect }) => {
			await show(details, accountLock.toAnswer(withLock));

			expect(readState(aiLock)).toBe(state);

			await enter(aiLock, "Erfunden");
			await click(label);

			expect(readDialog()?.at(-1)).toBe(effect);
		},
	);

	it("says at the top of every page of the account that it is locked, until the lock is lifted", async () => {
		await show(withoutLock, accountLock.toAnswer(withoutLock));

		expect(readBanner()).toEqual([]);

		await enter(accountLock, locked.reason);
		await click(accountLock.lockLabel);
		await click("Sperren");
		await answer(expectChange(accountLock), accountLock.toAnswer(withLock));
		await answer(expectLoad(accountLock), accountLock.toAnswer(withLock));

		expect(readBanner()).toEqual([isAccountLocked]);

		await click("Credits");
		await answer(backend.expectOne(`${accountsUrl}/credits`), {
			account: { ...account, isLocked: true },
			corrections: [],
		});

		expect(readBanner()).toEqual([isAccountLocked]);

		await click("Sperren");
		await answer(expectLoad(aiLock), withoutLock);
		await answer(expectLoad(accountLock), accountLock.toAnswer(withLock));
		await enter(accountLock, lifted.reason);
		await click(accountLock.liftLabel);
		await click("Aufheben");
		await answer(
			expectChange(accountLock),
			accountLock.toAnswer(withLiftedLock),
		);
		await answer(expectLoad(accountLock), accountLock.toAnswer(withLiftedLock));

		expect(readBanner()).toEqual([]);
	});

	it.each([
		{
			before: withoutLock,
			after: withLock,
			label: accountLock.lockLabel,
			confirmLabel: "Sperren",
			banner: [isAccountLocked],
		},
		{
			before: withLock,
			after: withLiftedLock,
			label: accountLock.liftLabel,
			confirmLabel: "Aufheben",
			banner: [],
		},
	])(
		"says so from the answer to the change on, also on another page, although the lock is not loaded again: $label",
		async ({ before, after, label, confirmLabel, banner }) => {
			await show(withoutLock, accountLock.toAnswer(before));
			await enter(accountLock, "Erfunden");
			await click(label);
			await click(confirmLabel);
			await answer(expectChange(accountLock), accountLock.toAnswer(after));

			expect(readBanner()).toEqual(banner);

			const reload = expectLoad(accountLock);
			await click("Rolle");
			await refuse(reload, 503);
			await answer(backend.expectOne(`${accountsUrl}/admin-role`), {
				hasAdminRole: false,
				changes: [],
			});

			expect(readBanner()).toEqual(banner);
		},
	);

	describe("of an account with the role admin", () => {
		const withRole: WholeAccountLockDetails = {
			...withoutLock,
			hasAdminRole: true,
		};
		const role =
			"Dieses Konto hat die Rolle admin. Entziehe ihm zuerst die Rolle, dann lässt es sich sperren.";

		it("offers to lock only the AI and leads to the role", async () => {
			await show(withoutLock, withRole);

			expect(readTexts("p", findSection(accountLock)).slice(0, 2)).toEqual([
				accountLock.isNotLocked,
				role,
			]);
			expect(readButtons(accountLock)).toEqual([]);
			expect(readButtons(aiLock)).toEqual([aiLock.lockLabel]);

			findSection(accountLock).querySelector("a")?.click();
			await settle();

			expect(TestBed.inject(Location).path()).toBe(
				`/user/${account.accountId}/rolle`,
			);

			await answer(backend.expectOne(`${accountsUrl}/admin-role`), {
				hasAdminRole: true,
				changes: [],
			});
		});

		it.each([
			{
				outcome: "refused",
				finish: (call: TestRequest) =>
					refuse(call, 409, "account-has-admin-role"),
				alert: conflictNotLoaded,
			},
			{
				outcome: "left without an answer",
				finish: loseAnswer,
				alert: unknown,
			},
		])(
			"says that nothing was stored when the account got it meanwhile and the lock was $outcome",
			async ({ finish, alert }) => {
				await show(withoutLock, accountLock.toAnswer(withoutLock));
				await enter(accountLock, locked.reason);
				await click(accountLock.lockLabel);
				await click("Sperren");
				await finish(expectChange(accountLock));
				await refuse(expectLoad(accountLock), 503);

				expect(readAlerts()).toEqual([alert]);

				await click(`Stand neu laden: ${accountLock.heading}`);
				await answer(expectLoad(accountLock), withRole);

				expect(readAlerts()).toEqual([
					"Das Konto wurde inzwischen geändert. Hier steht der aktuelle Stand, es wurde nichts gespeichert.",
				]);
				expect(readTexts("p", findSection(accountLock))).toContain(role);
				expect(readButtons(accountLock)).toEqual([]);
				expect(document.activeElement?.textContent).toBe(accountLock.heading);
			},
		);

		it("offers to lift a lock that is set nevertheless", async () => {
			await show(withoutLock, { ...withRole, ...withLock });

			expect(readState(accountLock)).toBe(accountLock.isLocked);
			expect(readButtons(accountLock)).toEqual([accountLock.liftLabel]);
		});
	});
});
