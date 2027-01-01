import { Location } from "@angular/common";
import type { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { RouterTestingHarness } from "@angular/router/testing";
import { apiOrigin, signIn } from "../../../testing/backend";
import {
	answer,
	click,
	findButton,
	readAlerts,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { Account, AccountAiUsage } from "../account";

describe("AccountAiUsage", () => {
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
	const { accountId } = account;
	const ownAccountId = "3f1c0f5e-0000-4000-8000-0000000000ff";
	const latest: AccountAiUsage = {
		from: "2026-03-30",
		to: "2026-03-31",
		orders: 1200,
		days: [
			{ day: "2026-03-30", orders: 0 },
			{ day: "2026-03-31", orders: 1200 },
		],
	};
	const withoutOrders: AccountAiUsage = {
		from: "2026-01-01",
		to: "2026-01-02",
		orders: 0,
		days: [
			{ day: "2026-01-01", orders: 0 },
			{ day: "2026-01-02", orders: 0 },
		],
	};
	let backend: HttpTestingController;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn(ownAccountId);
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const expectUsage = () => backend.expectOne(`${accountsUrl}/ai-usage`);

	/** Until the answer with the usage. */
	async function open(query = "", shown = account): Promise<void> {
		await RouterTestingHarness.create(
			`/user/${shown.accountId}/ki-nutzung${query}`,
		);
		await settle();
		await answer(backend.expectOne(`${accountsUrl}/search`), {
			accounts: [shown],
			hasMore: false,
		});
	}

	/** Until the answers for the last days and for the period of the address. */
	async function openOlderPeriod() {
		await open("?von=2026-01-01&bis=2026-01-02");
		const [lastDays, period] = backend.match(`${accountsUrl}/ai-usage`);
		return { lastDays, period };
	}

	const readCard = () => readTexts("app-account-ai-usage section p");

	const readRows = () => readTexts("app-account-ai-usage tbody :is(th, td)");

	it("shows the orders in total and per day, first for the last days, then for the chosen ones", async () => {
		await open();
		const lastDays = expectUsage();

		expect(lastDays.request.body).toEqual({ accountId });

		await answer(lastDays, latest);

		expect(readCard()).toEqual([
			"30.03.2026 bis 31.03.2026",
			"1.200",
			"Höchster Tageswert 1.200",
			"Aufträge am 31.03.2026: 1.200",
		]);
		expect(readRows()).toEqual(["30.03.2026", "0", "31.03.2026", "1.200"]);

		await click("Letzte 7 Tage");
		const week = expectUsage();

		expect(week.request.body).toEqual({
			accountId,
			from: "2026-03-25",
			to: "2026-03-31",
		});
		expect(TestBed.inject(Location).path()).toBe(
			`/user/${accountId}/ki-nutzung?von=2026-03-25&bis=2026-03-31`,
		);

		await answer(week, {
			from: "2026-03-25",
			to: "2026-03-31",
			orders: 3,
			days: [{ day: "2026-03-25", orders: 3 }],
		} satisfies AccountAiUsage);

		expect(readCard().slice(0, 2)).toEqual(["25.03.2026 bis 31.03.2026", "3"]);
		expect(readRows()).toEqual(["25.03.2026", "3"]);
	});

	it("says for the period of the address that there are no orders instead of drawing an empty chart", async () => {
		const { lastDays, period } = await openOlderPeriod();

		expect(period.request.body).toEqual({
			accountId,
			from: "2026-01-01",
			to: "2026-01-02",
		});

		await answer(lastDays, latest);
		await answer(period, withoutOrders);

		expect(readCard()).toEqual([
			"01.01.2026 bis 02.01.2026",
			"Keine Aufträge in diesem Zeitraum.",
		]);
		expect(readRows()).toEqual([]);
		expect(readAlerts()).toEqual([]);
	});

	it("says which orders count and leads to the locks and back", async () => {
		await open();
		await answer(expectUsage(), latest);

		expect(readTexts("app-account-ai-usage > p")[0]).toBe(
			"Gezählt wird jeder Auftrag an die KI, den dieses Konto ausgelöst hat, auch wenn ein anderes Konto bezahlt hat. Tage zählen nach deutscher Zeit. Aufträge, die ein inzwischen gelöschtes Konto bezahlt hat, fehlen hier. Mit dem Verbrauch der KI sind die Zahlen nicht vergleichbar, dort zählen die Antworten.",
		);

		await click("Zu den Sperren dieses Kontos");

		expect(TestBed.inject(Location).path()).toBe(`/user/${accountId}/sperren`);

		for (const path of ["ai-lock", "lock"]) {
			await refuse(backend.expectOne(`${accountsUrl}/${path}`), 503);
		}

		await click("KI-Nutzung");
		await answer(expectUsage(), latest);

		expect(readCard()[1]).toBe("1.200");
	});

	it("offers a retry when the usage cannot be loaded and keeps the focus", async () => {
		await open();
		await refuse(expectUsage(), 503);

		expect(readAlerts()).toEqual(["Die Nutzung konnte nicht geladen werden."]);

		const retry = findButton("Erneut versuchen");
		retry.focus();
		await click("Erneut versuchen");
		await click("Erneut versuchen");

		expect(readAlerts()).toEqual([]);
		expect(readTexts("[role=status]")).toEqual(["Die Nutzung wird geladen."]);
		expect(document.activeElement).toBe(retry);

		await answer(expectUsage(), latest);

		expect(readCard()[1]).toBe("1.200");
		expect(document.activeElement?.textContent).toBe("KI-Nutzung");
	});

	describe("when the account was deleted meanwhile", () => {
		const expectOnlyMissing = () => {
			expect(readAlerts()).toEqual([
				"Zu dieser Konto-ID gibt es kein Konto. Ein Konto entsteht erst mit der ersten Anmeldung. Vielleicht wurde es auch gelöscht.",
			]);
			expect(document.querySelector("app-account-ai-usage")).toBeNull();
		};

		it.each([
			{
				whose: "another",
				shown: account,
				status: 404,
				type: "account-not-found",
			},
			{
				whose: "the own",
				shown: { ...account, accountId: ownAccountId },
				status: 410,
				type: "account-gone",
			},
		])(
			"shows only that there is none: $whose",
			async ({ shown, status, type }) => {
				await open("", shown);
				await refuse(expectUsage(), status, type);

				expectOnlyMissing();
			},
		);

		it("shows no usage that was loaded just before", async () => {
			const { lastDays, period } = await openOlderPeriod();
			await answer(period, withoutOrders);
			await refuse(lastDays, 404, "account-not-found");

			expectOnlyMissing();
		});
	});
});
