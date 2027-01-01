import type { HttpTestingController } from "@angular/common/http/testing";
import {
	account,
	accountsUrl,
	openAccountPage,
} from "../../../testing/account";
import { ownAccountId, signIn } from "../../../testing/backend";
import {
	answer,
	click,
	findButton,
	loseAnswer,
	readAlerts,
	readTexts,
	refuse,
} from "../../../testing/page";
import type {
	Account,
	AccountSubscriptions,
	RefreshedAccountSubscriptions,
	Subscription,
} from "../account";

describe("AccountSubscriptions", () => {
	const running: Subscription = {
		productId: "prodExample",
		status: "active",
		periodStartsAt: new Date(2026, 5, 1, 8, 5).getTime(),
		periodEndsAt: new Date(2026, 6, 1, 8, 5).getTime(),
		paidPeriodStartsAt: new Date(2026, 5, 1, 8, 5).getTime(),
		paidPeriodEndsAt: new Date(2026, 6, 1, 8, 5).getTime(),
		refundedPeriodStartsAt: null,
		isActive: true,
		autoRenewalStatus: "will_renew",
		isListed: true,
		isSandbox: false,
		fetchedAt: new Date(2026, 5, 2, 9, 30).getTime(),
	};
	const expired: Subscription = {
		...running,
		status: "expired",
		isActive: false,
		autoRenewalStatus: "will_not_renew",
	};
	const notListed = {
		...running,
		status: null,
		isActive: false,
		isListed: false,
	};
	const period = "01.06.2026, 08:05 Uhr bis 01.07.2026, 08:05 Uhr";
	const runningCard = [
		"Produkt prodExample",
		"Aktiv",
		"Status bei RevenueCat Aktiv",
		"Verlängerung Verlängert sich",
		`Zeitraum ${period}`,
		`Zuletzt bezahlt ${period}`,
		"Zuletzt abgefragt 02.06.2026, 09:30 Uhr",
	];
	const ask = "Bei RevenueCat neu abfragen";
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn();
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const expectLoad = () => backend.expectOne(`${accountsUrl}/subscriptions`);

	const expectRefresh = () =>
		backend.expectOne(`${accountsUrl}/subscription-refreshes`);

	/** Until the answer with the subscriptions. */
	async function open(changes?: Partial<Account>): Promise<void> {
		page = await openAccountPage(backend, "abo", changes);
	}

	async function show(
		subscriptions: Subscription[],
		changes?: Partial<Account>,
	): Promise<void> {
		await open(changes);
		await answer(expectLoad(), {
			account: { ...account, ...changes },
			subscriptions,
		} satisfies AccountSubscriptions);
	}

	const answerRefresh = (
		subscriptions: Subscription[],
		subscriptionChanged: boolean,
	) =>
		answer(expectRefresh(), {
			account,
			subscriptions,
			subscriptionChanged,
		} satisfies RefreshedAccountSubscriptions);

	/** The heading, the badges, then each name with its value. */
	const readCards = () =>
		Array.from(
			page.querySelectorAll("app-account-subscriptions section"),
			(card) => {
				const values = readTexts("dd", card);
				return [
					...readTexts("h3, [data-slot=badge]", card),
					...readTexts("dt", card).map((name, index) =>
						[name, values[index]].join(" "),
					),
				];
			},
		);

	const readWarnings = () =>
		readTexts("app-account-subscriptions section [appMessage]");

	describe("stored state", () => {
		it("shows a running one and asks only for this account", async () => {
			await open();
			const load = expectLoad();

			expect(load.request.body).toEqual({ accountId: account.accountId });

			await answer(load, { account, subscriptions: [running] });

			expect(readCards()).toEqual([runningCard]);
			expect(readWarnings()).toEqual([]);
			expect(readAlerts()).toEqual([]);
		});

		it("shows an expired and a refunded one, in the order of the answer", async () => {
			await show([
				{ ...expired, refundedPeriodStartsAt: expired.paidPeriodStartsAt },
				{ ...expired, isSandbox: true },
			]);

			expect(readCards()).toEqual([
				[
					"Produkt prodExample",
					"Nicht aktiv",
					"Status bei RevenueCat Abgelaufen",
					"Verlängerung Verlängert sich nicht",
					`Zeitraum ${period}`,
					`Zuletzt bezahlt ${period}`,
					"Erstattet Zeitraum ab 01.06.2026, 08:05 Uhr",
					"Zuletzt abgefragt 02.06.2026, 09:30 Uhr",
				],
				[
					"Produkt prodExample",
					"Nicht aktiv",
					"Testumgebung",
					"Status bei RevenueCat Abgelaufen",
					"Verlängerung Verlängert sich nicht",
					`Zeitraum ${period}`,
					`Zuletzt bezahlt ${period}`,
					"Zuletzt abgefragt 02.06.2026, 09:30 Uhr",
				],
			]);
		});

		it("shows a refunded one as not active although RevenueCat reports it as active again", async () => {
			await show([
				{
					...running,
					isActive: false,
					refundedPeriodStartsAt: running.paidPeriodStartsAt,
				},
			]);

			expect(readCards()).toEqual([
				[
					"Produkt prodExample",
					"Nicht aktiv",
					"Status bei RevenueCat Aktiv",
					"Verlängerung Verlängert sich",
					`Zeitraum ${period}`,
					`Zuletzt bezahlt ${period}`,
					"Erstattet Zeitraum ab 01.06.2026, 08:05 Uhr",
					"Zuletzt abgefragt 02.06.2026, 09:30 Uhr",
				],
			]);
		});

		it("claims neither a status nor a renewal for one that RevenueCat no longer lists", async () => {
			await show([notListed]);

			expect(readWarnings()).toEqual([
				"RevenueCat führt dieses Abo nicht mehr für dieses Konto, etwa nach einer Übertragung auf ein anderes. Hier steht, was zuletzt bekannt war.",
			]);
			expect(readCards()).toEqual([
				[
					"Produkt prodExample",
					"Nicht aktiv",
					`Zeitraum ${period}`,
					`Zuletzt bezahlt ${period}`,
					"Zuletzt abgefragt 02.06.2026, 09:30 Uhr",
				],
			]);
		});

		it("says what RevenueCat leaves open", async () => {
			await show([
				{
					...running,
					productId: null,
					status: "paused",
					periodEndsAt: null,
					paidPeriodStartsAt: null,
					paidPeriodEndsAt: null,
					autoRenewalStatus: null,
				},
			]);

			expect(readCards()).toEqual([
				[
					"Ohne Produkt",
					"Aktiv",
					"Status bei RevenueCat Pausiert",
					"Verlängerung Unbekannt",
					"Zeitraum 01.06.2026, 08:05 Uhr bis auf Weiteres",
					"Zuletzt bezahlt Bisher kein Zeitraum",
					"Zuletzt abgefragt 02.06.2026, 09:30 Uhr",
				],
			]);
		});

		it("shows a status and a renewal it does not know yet as RevenueCat calls them", async () => {
			await show([
				{
					...running,
					status: "future_status",
					autoRenewalStatus: "future_renewal",
				},
			]);

			expect(readCards()[0].slice(2, 4)).toEqual([
				"Status bei RevenueCat future_status",
				"Verlängerung future_renewal",
			]);
		});

		it("says when somebody else pays for the account", async () => {
			await show([], { isPaidByOther: true });

			expect(page.textContent).toContain(
				"Für dieses Konto bezahlt gerade ein anderes über eine Abo-Teilung. Dessen Abo steht hier nicht.",
			);
		});

		it("offers a retry when it cannot be loaded", async () => {
			await open();
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual(["Das Abo konnte nicht geladen werden."]);

			findButton("Erneut versuchen").focus();
			await click("Erneut versuchen");

			expect(document.activeElement?.textContent).toBe("Abo");

			await answer(expectLoad(), { account, subscriptions: [running] });

			expect(readAlerts()).toEqual([]);
			expect(readCards()).toEqual([runningCard]);
		});
	});

	describe("query at RevenueCat", () => {
		const readOutcome = () =>
			readTexts("app-account-subscriptions :is([role=status], [role=alert])");

		it("finds a purchase that was missing, without a confirmation, and sends nothing twice", async () => {
			await show([]);

			expect(page.textContent).toContain(
				"Zu diesem Konto ist kein Abo gespeichert.",
			);

			await click(ask);
			await click(ask);

			expect(readOutcome()).toEqual(["RevenueCat wird abgefragt."]);

			const call = expectRefresh();

			expect(call.request.body).toEqual({ accountId: account.accountId });

			await answer(call, {
				account,
				subscriptions: [running],
				subscriptionChanged: true,
			} satisfies RefreshedAccountSubscriptions);

			expect(readCards()).toEqual([runningCard]);
			expect(readOutcome()).toEqual([
				"Am Abo hat sich seit der letzten Abfrage etwas geändert. Hier steht der neue Stand.",
			]);
		});

		it("says when nothing has changed since the last query and shows when this one was", async () => {
			await show([running]);
			await click(ask);
			await answerRefresh(
				[{ ...running, fetchedAt: new Date(2026, 5, 3, 7, 0).getTime() }],
				false,
			);

			expect(readOutcome()).toEqual([
				"Am Abo hat sich seit der letzten Abfrage durch Murmli nichts geändert. Hier steht der aktuelle Stand.",
			]);
			expect(readCards()[0].at(-1)).toBe(
				"Zuletzt abgefragt 03.06.2026, 07:00 Uhr",
			);
		});

		it("says when RevenueCat knows none either", async () => {
			await show([]);
			await click(ask);
			await answerRefresh([], false);

			expect(readOutcome()).toEqual([
				"Auch RevenueCat kennt derzeit kein Abo zu diesem Konto.",
			]);
		});

		it.each([
			{
				failure: "RevenueCat cannot be reached",
				fail: () => refuse(expectRefresh(), 502, "store-unavailable"),
				message:
					"RevenueCat ist gerade nicht erreichbar. Hier steht weiter der gespeicherte Stand.",
			},
			{
				failure: "the answer is lost",
				fail: () => loseAnswer(expectRefresh()),
				message:
					"Die Abfrage ist fehlgeschlagen. Diese Seite zeigt vielleicht einen alten Stand. Du kannst gefahrlos noch einmal abfragen.",
			},
		])(
			"keeps the stored state and can be repeated when $failure",
			async ({ fail, message }) => {
				await show([running]);
				await click(ask);
				await fail();

				expect(readAlerts()).toEqual([message]);
				expect(readCards()).toEqual([runningCard]);

				await click(ask);
				await answerRefresh([expired], true);

				expect(readAlerts()).toEqual([]);
				expect(readCards()[0][2]).toBe("Status bei RevenueCat Abgelaufen");
			},
		);
	});

	describe("when the account was deleted meanwhile", () => {
		const expectOnlyMissing = () => {
			expect(readAlerts()).toEqual([
				"Zu dieser Konto-ID gibt es kein Konto. Ein Konto entsteht erst mit der ersten Anmeldung. Vielleicht wurde es auch gelöscht.",
			]);
			expect(page.querySelector("app-account-subscriptions")).toBeNull();
		};

		it("shows only that there is none when the own one is loaded", async () => {
			await open({ accountId: ownAccountId });
			await refuse(expectLoad(), 410, "account-gone");

			expectOnlyMissing();
		});

		it("shows only that there is none when another one is queried", async () => {
			await show([running]);
			await click(ask);
			await refuse(expectRefresh(), 404, "account-not-found");

			expectOnlyMissing();
		});
	});
});
