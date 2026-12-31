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
	findButton,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { Account, AccountRole, AdminRoleChange } from "../account";

describe("AccountRole", () => {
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
	const granted: AdminRoleChange = {
		isGranted: true,
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: "Max Muster",
	};
	const revoked: AdminRoleChange = {
		isGranted: false,
		changedAt: new Date(2026, 1, 4, 5, 6).getTime(),
		changedBy: null,
	};
	const withoutRole: AccountRole = { hasAdminRole: false, changes: [] };
	const withRole: AccountRole = { hasAdminRole: true, changes: [granted] };
	const hasAccess = "Dieses Konto hat Zugang zum Admin-Bereich.";
	const hasNoAccess = "Dieses Konto hat keinen Zugang zum Admin-Bereich.";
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

	const expectLoad = () => backend.expectOne(`${accountsUrl}/admin-role`);

	const expectChange = () =>
		backend.expectOne(`${accountsUrl}/admin-role-changes`);

	/** Until the answer with the role. */
	async function open(changes: Partial<Account> = {}): Promise<void> {
		const shown = { ...account, ...changes };
		const harness = await RouterTestingHarness.create(
			`/user/${shown.accountId}/rolle`,
		);
		page = harness.fixture.nativeElement;
		await settle();
		await answer(backend.expectOne(`${accountsUrl}/search`), {
			accounts: [shown],
			hasMore: false,
		});
	}

	async function show(role: AccountRole): Promise<void> {
		await open();
		await answer(expectLoad(), role);
	}

	/** Until the answer to the change. */
	async function grant(): Promise<TestRequest> {
		await show(withoutRole);
		await click("Rolle vergeben");
		await click("Vergeben");
		return expectChange();
	}

	const readState = () => readTexts("app-account-role p")[0];

	const readButtons = () => readTexts("app-account-role button");

	it("shows the role with its history and asks only for this account", async () => {
		await open();
		const load = expectLoad();

		expect(load.request.body).toEqual({ accountId: account.accountId });

		await answer(load, { hasAdminRole: false, changes: [revoked, granted] });

		expect(readState()).toBe(hasNoAccess);
		expect(readHistory()).toEqual([
			["04.02.2026, 05:06 Uhr, Gelöschtes Konto", "Entzogen"],
			["03.02.2026, 04:05 Uhr, Max Muster", "Vergeben"],
		]);
	});

	it.each([
		{
			before: withoutRole,
			after: withRole,
			label: "Rolle vergeben",
			confirmLabel: "Vergeben",
			effects: [
				"Die Person darf danach alles im Admin-Bereich, auch anderen die Rolle geben und nehmen. Das gilt ab ihrer nächsten Anfrage.",
			],
			state: hasAccess,
			outcome: "Die Rolle wurde vergeben.",
			next: "Rolle entziehen",
		},
		{
			before: withRole,
			after: { hasAdminRole: false, changes: [revoked, granted] },
			label: "Rolle entziehen",
			confirmLabel: "Entziehen",
			effects: [
				"Die Person hat danach keinen Zugang mehr. Das gilt ab ihrer nächsten Anfrage.",
				"Steht sie auf der Liste der Umgebung, bekommt sie die Rolle mit einem neuen Konto wieder.",
			],
			state: hasNoAccess,
			outcome: "Die Rolle wurde entzogen.",
			next: "Rolle vergeben",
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
			await show(before);
			await click(label);

			expect(readDialog()).toEqual([
				`${label}?`,
				"Erika Beispiel",
				account.accountId,
				...effects,
			]);

			await click("Abbrechen");
			await click(label);
			await click(confirmLabel);
			const call = expectChange();

			expect(call.request.body).toEqual({
				accountId: account.accountId,
				isGranted: after.hasAdminRole,
			});

			await answer(call, after);
			await answer(expectLoad(), after);

			expect(readState()).toBe(state);
			expect(readHistory()).toHaveLength(after.changes.length);
			expect(readTexts("[role=status]")).toEqual([outcome]);
			expect(readButtons()).toEqual([next]);
		},
	);

	it("offers no change of the own role and says why", async () => {
		await open({ accountId: ownAccountId });
		await answer(expectLoad(), withRole);

		expect(readState()).toBe(hasAccess);
		expect(readButtons()).toEqual([]);
		expect(page.textContent).toContain(
			"Die eigene Rolle kannst du dir nicht entziehen.",
		);
	});

	it("sends nothing twice", async () => {
		const call = await grant();
		await click("Rolle vergeben");

		expect(readDialog()).toBeNull();
		expect(readTexts("[role=status]")).toEqual([
			"Die Änderung wird gespeichert.",
		]);

		await answer(call, withRole);
		await answer(expectLoad(), withRole);
	});

	it("overwrites no change made in the meantime, shows it and lets the person decide anew", async () => {
		await refuse(await grant(), 409, "admin-role-changed");
		await answer(expectLoad(), withRole);

		expect(readAlerts()).toEqual([
			"Das Konto wurde inzwischen geändert. Hier steht der aktuelle Stand, es wurde nichts gespeichert. Entscheide neu.",
		]);
		expect(readState()).toBe(hasAccess);
		expect(readHistory()).toHaveLength(1);
		expect(readButtons()).toEqual(["Rolle entziehen"]);
	});

	describe("of a locked account", () => {
		const isLocked =
			"Dieses Konto ist gesperrt. Hebe zuerst die Sperre auf, dann lässt sich die Rolle vergeben.";

		it("cannot be granted, and the page leads to the lock", async () => {
			await open({ isLocked: true });
			await answer(expectLoad(), withoutRole);

			expect(readTexts("app-account-role p").slice(0, 2)).toEqual([
				hasNoAccess,
				isLocked,
			]);
			expect(readButtons()).toEqual([]);

			await click("Sperre");

			expect(TestBed.inject(Location).path()).toBe(
				`/user/${account.accountId}/sperren`,
			);

			for (const path of ["ai-lock", "lock"]) {
				await refuse(backend.expectOne(`${accountsUrl}/${path}`), 503);
			}
		});

		it("is not granted when the lock came meanwhile", async () => {
			await refuse(await grant(), 409, "account-is-locked");
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([
				"Das Konto wurde inzwischen geändert, der aktuelle Stand konnte aber nicht geladen werden. Es wurde nichts gespeichert.",
			]);

			await click("Stand neu laden");
			await answer(expectLoad(), withoutRole);

			expect(readAlerts()).toEqual([
				"Das Konto wurde inzwischen geändert. Hier steht der aktuelle Stand, es wurde nichts gespeichert.",
			]);
			expect(readTexts("app-account-role p")).toContain(isLocked);
			expect(readTexts("app-account-page > section .warning-box")).toEqual([
				"Dieses Konto ist gesperrt und kann nur noch lesen.",
			]);
			expect(readButtons()).toEqual([]);
			expect(document.activeElement?.textContent).toBe("Rolle admin");
		});

		it("can be revoked where it was granted nevertheless", async () => {
			await open({ isLocked: true });
			await answer(expectLoad(), withRole);

			expect(readButtons()).toEqual(["Rolle entziehen"]);
		});
	});

	it.each([
		{ stored: withRole, alerts: [], outcomes: ["Die Rolle wurde vergeben."] },
		{
			stored: withoutRole,
			alerts: ["Das Speichern ist fehlgeschlagen. Bitte versuche es erneut."],
			outcomes: [],
		},
	])(
		"finds out by loading whether a change without an answer was stored: $stored.hasAdminRole",
		async ({ stored, alerts, outcomes }) => {
			await loseAnswer(await grant());
			await answer(expectLoad(), stored);

			expect(readAlerts()).toEqual(alerts);
			expect(readTexts("[role=status]")).toEqual(outcomes);
			expect(readButtons()).toHaveLength(1);
		},
	);

	it("offers only to load again after an unknown outcome until that succeeds", async () => {
		const reload = "Stand neu laden";
		const unknown =
			"Es ist unklar, ob die Änderung gespeichert wurde. Lade den Stand neu, bevor du es noch einmal versuchst.";
		await loseAnswer(await grant());
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual([unknown]);
		expect(readButtons()).toEqual([reload]);
		expect(document.activeElement?.textContent).toBe("Rolle admin");

		findButton(reload).focus();
		await click(reload);
		await click(reload);

		expect(readAlerts()).toEqual([]);
		expect(readButtons()).toEqual([reload]);

		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual([unknown]);

		await click(reload);
		await answer(expectLoad(), withRole);

		expect(readAlerts()).toEqual([]);
		expect(readState()).toBe(hasAccess);
		expect(readButtons()).toEqual(["Rolle entziehen"]);
		expect(document.activeElement?.textContent).toBe("Rolle admin");
	});

	it.each([
		{
			outcome: "saved",
			finish: (call: TestRequest) => answer(call, withRole),
			alert:
				"Die Rolle konnte nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.",
			outcomes: ["Die Rolle wurde vergeben."],
			alertsOnceLoaded: [],
		},
		{
			outcome: "refused",
			finish: (call: TestRequest) => refuse(call, 409, "admin-role-changed"),
			alert:
				"Das Konto wurde inzwischen geändert, der aktuelle Stand konnte aber nicht geladen werden. Es wurde nichts gespeichert.",
			outcomes: [],
			alertsOnceLoaded: [
				"Das Konto wurde inzwischen geändert. Hier steht der aktuelle Stand, es wurde nichts gespeichert. Entscheide neu.",
			],
		},
	])(
		"says that a change was $outcome although the role cannot be loaded again",
		async ({ finish, alert, outcomes, alertsOnceLoaded }) => {
			await finish(await grant());
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([alert]);
			expect(readTexts("[role=status]")).toEqual(outcomes);

			await click("Stand neu laden");
			await answer(expectLoad(), withRole);

			expect(readAlerts()).toEqual(alertsOnceLoaded);
			expect(readTexts("[role=status]")).toEqual(outcomes);
		},
	);

	it("offers a retry when the role cannot be loaded", async () => {
		await open();
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual(["Die Rolle konnte nicht geladen werden."]);
		expect(document.activeElement).toBe(document.body);

		await click("Erneut versuchen");
		await answer(expectLoad(), withoutRole);

		expect(readAlerts()).toEqual([]);
		expect(readState()).toBe(hasNoAccess);
	});

	describe("when an account was deleted meanwhile", () => {
		const expectOnlyMissing = () => {
			expect(readAlerts()).toEqual([
				"Zu dieser Konto-ID gibt es kein Konto. Ein Konto entsteht erst mit der ersten Anmeldung. Vielleicht wurde es auch gelöscht.",
			]);
			expect(page.querySelector("app-account-role")).toBeNull();
		};

		it.each([
			{
				whose: "another",
				accountId: account.accountId,
				status: 404,
				type: "account-not-found",
			},
			{
				whose: "the own",
				accountId: ownAccountId,
				status: 410,
				type: "account-gone",
			},
		])(
			"shows only that there is none once the role of $whose account is loaded",
			async ({ accountId, status, type }) => {
				await open({ accountId });
				await refuse(expectLoad(), status, type);

				expectOnlyMissing();
			},
		);

		it("shows only that there is none after a change, without loading again", async () => {
			await refuse(await grant(), 404, "account-not-found");

			expectOnlyMissing();
		});

		it("does not take the own account for the one on the page after a change", async () => {
			await refuse(await grant(), 410, "account-gone");
			await refuse(expectLoad(), 403, "admin-access-missing");

			expect(page.querySelector("app-account-role")).not.toBeNull();
		});
	});
});
