import { Location } from "@angular/common";
import type { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { RouterTestingHarness } from "@angular/router/testing";
import { apiOrigin, signIn } from "../../../testing/backend";
import {
	answer,
	click,
	findButton,
	readAlerts,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { ChangeLogPage, LoggedChange } from "../logged-change";

describe("ChangeLog", () => {
	const logUrl = `${apiOrigin}/v1/admin/change-log`;
	const person = {
		accountId: "3f1c0f5e-0000-4000-8000-000000000001",
		displayName: "Erika Beispiel",
	};
	const account = {
		accountId: "3f1c0f5e-0000-4000-8000-000000000002",
		displayName: "Max Muster",
	};
	const head = {
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: person.displayName,
		reason: null,
		account: null,
	};
	const author = "03.02.2026, 04:05 Uhr, Erika Beispiel";
	const model = { provider: "anthropic", model: "example-model" };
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

	const expectPersons = () => backend.expectOne(`${logUrl}/authors`);

	async function open(address = "/protokoll"): Promise<void> {
		const harness = await RouterTestingHarness.create(address);
		page = harness.fixture.nativeElement;
		await settle();
		await answer(expectPersons(), { accounts: [person, account] });
	}

	function expectLog(
		area: string | null,
		changedByAccountId: string | null,
		cursor: string | null = null,
	) {
		const call = backend.expectOne(logUrl);
		expect(call.request.method).toBe("POST");
		expect(call.request.body).toEqual({ area, changedByAccountId, cursor });
		return call;
	}

	const createPage = (
		reasons: string[],
		nextCursor: string | null = null,
	): ChangeLogPage => ({
		entries: reasons.map((reason) => ({
			...head,
			area: "aiPause",
			isPaused: true,
			reason,
		})),
		nextCursor,
	});

	const readReasons = () => readHistory(page).map((texts) => texts.at(-1));

	const findChoices = () => Array.from(page.querySelectorAll("select"));

	const readChoices = () => findChoices().map(({ value }) => value);

	async function choose(index: 0 | 1, value: string): Promise<void> {
		const choice = findChoices()[index];
		choice.value = value;
		choice.dispatchEvent(new Event("change"));
		await settle();
	}

	const readAddress = () => TestBed.inject(Router).url;

	it.each<[LoggedChange, string[], string]>([
		[
			{
				...head,
				area: "creditCorrections",
				amount: -1500,
				reason: "x",
				account,
			},
			[
				"Korrekturen von Credits",
				`Max Muster ${account.accountId}`,
				"-1.500 Credits",
				"x",
			],
			`/user/${account.accountId}/credits`,
		],
		[
			{ ...head, area: "adminRole", isGranted: true, account },
			["Rolle admin", `Max Muster ${account.accountId}`, "Vergeben"],
			`/user/${account.accountId}/rolle`,
		],
		[
			{ ...head, area: "aiLock", isLocked: true, reason: "x", account },
			["Sperre der KI", `Max Muster ${account.accountId}`, "Gesperrt", "x"],
			`/user/${account.accountId}/sperren`,
		],
		[
			{ ...head, area: "accountLock", isLocked: false, reason: "x", account },
			[
				"Sperre eines Kontos",
				`Max Muster ${account.accountId}`,
				"Aufgehoben",
				"x",
			],
			`/user/${account.accountId}/sperren`,
		],
		[
			{
				...head,
				area: "minimumAppVersion",
				platform: "ios",
				oldVersion: null,
				newVersion: "7.8.9",
				reason: "x",
			},
			["Mindestversion der App", "iOS", "x", "keine Mindestversion", "7.8.9"],
			"/mindestversion",
		],
		[
			{
				...head,
				area: "billingSettings",
				settingName: "SubscriptionQuota.prodExample",
				valueKind: "integer",
				oldValue: null,
				newValue: "1234",
			},
			[
				"Einstellungen zu Abo und Credits",
				"Kontingent, Produkt prodExample",
				"kein Eintrag",
				"1.234",
			],
			"/credits-preise",
		],
		[
			{
				...head,
				area: "aiPrices",
				model: "example-model",
				oldState: null,
				newState: {
					validFrom: "2026-02-01",
					inputPerMillionTokens: 11.5,
					outputPerMillionTokens: 22,
				},
			},
			[
				"Preise der KI",
				"Angelegt: example-model",
				"kein Preis",
				"ab 01.02.2026: Input 11,50 $, Output 22,00 $ je Million Tokens",
			],
			"/ki-preise",
		],
		[
			{
				...head,
				area: "aiModels",
				actionKind: "refineShoppingListItem",
				oldModel: null,
				newModel: model,
			},
			[
				"Modelle der KI",
				"Bereinigen eines rohen Eintrags",
				"kein Modell",
				"example-model (Anthropic)",
			],
			"/ki-modelle",
		],
		[
			{
				...head,
				area: "aiKeys",
				provider: "anthropic",
				name: "Zweiter",
				lastCharacters: "0001",
				oldPosition: 1,
				newPosition: 2,
			},
			[
				"Schlüssel der KI",
				"Verschoben: Zweiter (…0001), Anthropic",
				"Position 1",
				"Position 2",
			],
			"/ki-schluessel",
		],
		[
			{ ...head, area: "aiPause", isPaused: true, reason: "x" },
			["Pause der KI", "Pausiert", "x"],
			"/ki-pause",
		],
	])(
		"says what has changed and leads to where it can be changed: $area",
		async (change, texts, address) => {
			await open();
			await answer(expectLog(null, null), {
				entries: [change],
				nextCursor: null,
			});

			expect(readHistory(page)).toEqual([[author, ...texts]]);
			expect(page.querySelector("li a")?.getAttribute("href")).toBe(address);
		},
	);

	it("shows a kind it does not know with its key instead of leaving it out", async () => {
		await open();
		await answer(expectLog(null, null), {
			entries: [{ ...head, area: "somethingNew", reason: "x", account }],
			nextCursor: null,
		});

		expect(readHistory(page)).toEqual([
			[
				author,
				"somethingNew",
				`Max Muster ${account.accountId}`,
				"Diese Art einer Änderung kennt die Seite noch nicht.",
				"x",
			],
		]);
		expect(page.querySelector("li a")).toBeNull();
	});

	it("shows the values of a setting that the server no longer knows as they are", async () => {
		await open();
		await answer(expectLog(null, null), {
			entries: [
				{
					...head,
					area: "billingSettings",
					settingName: "Removed",
					valueKind: null,
					oldValue: "00:41:00",
					newValue: "7",
				},
			],
			nextCursor: null,
		} satisfies ChangeLogPage);

		expect(readHistory(page)[0].slice(2)).toEqual([
			"Removed",
			"„00:41:00“",
			"„7“",
		]);
		expect(page.querySelector("li a")).toBeNull();
	});

	it("says when a person is gone or has no name", async () => {
		await open();
		await answer(expectLog(null, null), {
			entries: [
				{
					...head,
					area: "adminRole",
					isGranted: false,
					changedBy: null,
					account: { ...account, displayName: null },
				},
			],
			nextCursor: null,
		} satisfies ChangeLogPage);

		expect(readHistory(page)[0].slice(0, 3)).toEqual([
			"03.02.2026, 04:05 Uhr, Gelöschtes Konto",
			"Rolle admin",
			`Ohne Anzeigenamen ${account.accountId}`,
		]);
	});

	it("filters by area and by person, alone and together", async () => {
		await open();

		expect(Array.from(findChoices()[1].options, ({ text }) => text)).toEqual([
			"Alle Personen",
			`Erika Beispiel, ${person.accountId}`,
			`Max Muster, ${account.accountId}`,
		]);

		await answer(expectLog(null, null), createPage(["all"]));
		await choose(0, "aiPause");
		await answer(expectLog("aiPause", null), createPage(["area"]));

		expect(readReasons()).toEqual(["area"]);

		await choose(1, person.accountId);
		await answer(expectLog("aiPause", person.accountId), createPage(["both"]));

		expect(readReasons()).toEqual(["both"]);

		await choose(0, "");
		await answer(expectLog(null, person.accountId), createPage(["person"]));

		expect(readReasons()).toEqual(["person"]);
		expect(readChoices()).toEqual(["", person.accountId]);
	});

	it("keeps only the area in the address, where a reload finds it", async () => {
		TestBed.inject(Router).setUpLocationChangeListener();
		await open("/protokoll?bereich=aiPause");

		expect(readChoices()).toEqual(["aiPause", ""]);

		await answer(expectLog("aiPause", null), createPage(["x"]));
		await choose(1, person.accountId);
		await answer(expectLog("aiPause", person.accountId), createPage(["x"]));

		expect(readAddress()).toBe("/protokoll?bereich=aiPause");

		await choose(0, "aiLock");
		await answer(expectLog("aiLock", person.accountId), createPage([]));

		expect(readAddress()).toBe("/protokoll?bereich=aiLock");

		TestBed.inject(Location).back();
		await settle();
		await answer(expectLog("aiPause", person.accountId), createPage(["x"]));

		expect(readChoices()).toEqual(["aiPause", person.accountId]);
	});

	it("shows everything for an area in the address that it does not know", async () => {
		await open("/protokoll?bereich=somethingNew");
		await answer(expectLog(null, null), createPage(["x"]));

		expect(readChoices()).toEqual(["", ""]);
		expect(readReasons()).toEqual(["x"]);
	});

	it("says that there is no change, with a filter that there is none for it", async () => {
		await open();
		await answer(expectLog(null, null), createPage([]));

		expect(readTexts("li [role=status]", page)).toEqual([
			"Bisher keine Änderung.",
		]);

		await choose(1, person.accountId);
		await answer(expectLog(null, person.accountId), createPage([]));

		expect(readTexts("li [role=status]", page)).toEqual([
			"Zu dieser Auswahl gibt es keine Änderung.",
		]);

		await choose(1, "");
		await answer(expectLog(null, null), createPage([]));
		await choose(0, "aiPause");
		await answer(expectLog("aiPause", null), createPage([]));

		expect(readTexts("li [role=status]", page)).toEqual([
			"Zu dieser Auswahl gibt es keine Änderung.",
		]);
	});

	it("offers a retry when the changes cannot be loaded", async () => {
		await open("/protokoll?bereich=aiPause");
		await refuse(expectLog("aiPause", null), 503);

		expect(readAlerts()).toEqual([
			"Das Protokoll konnte nicht geladen werden.",
		]);

		findButton("Erneut versuchen").focus();
		await click("Erneut versuchen");

		expect(readTexts("[role=status]")).toEqual(["Das Protokoll wird geladen."]);

		await answer(expectLog("aiPause", null), createPage(["x"]));

		expect(readReasons()).toEqual(["x"]);
		expect(document.activeElement?.tagName).toBe("OL");
	});

	it("keeps the changes when the persons cannot be loaded and tries again", async () => {
		const harness = await RouterTestingHarness.create("/protokoll");
		page = harness.fixture.nativeElement;
		await settle();

		expect(readTexts("[role=status]")).toEqual([
			"Die Personen werden geladen.",
			"Das Protokoll wird geladen.",
		]);

		await refuse(expectPersons(), 503);
		await answer(expectLog(null, null), createPage(["x"]));

		expect(readAlerts()).toEqual([
			"Die Personen konnten nicht geladen werden.",
		]);
		expect(readReasons()).toEqual(["x"]);

		findButton("Personen erneut laden").focus();
		await click("Personen erneut laden");

		expect(readTexts("[role=status]")).toEqual([
			"Die Personen werden geladen.",
		]);

		await answer(expectPersons(), { accounts: [person] });

		expect(findChoices()[1].options).toHaveLength(2);
		expect(document.activeElement).toBe(findChoices()[1]);
	});

	describe("older changes", () => {
		const clickOlder = () => click("Ältere Einträge laden");

		it("appends them page by page until there are no more", async () => {
			await open("/protokoll?bereich=aiPause");
			await answer(expectLog("aiPause", null), createPage(["4", "3"], "first"));
			findButton("Ältere Einträge laden").focus();
			await clickOlder();
			await clickOlder();

			expect(readTexts("[role=status]")).toEqual([
				"Ältere Einträge werden geladen.",
			]);

			await answer(
				expectLog("aiPause", null, "first"),
				createPage(["2"], "second"),
			);

			expect(readReasons()).toEqual(["4", "3", "2"]);

			await clickOlder();
			await answer(expectLog("aiPause", null, "second"), createPage(["1"]));

			expect(readReasons()).toEqual(["4", "3", "2", "1"]);
			expect(readTexts("button", page)).toEqual([]);
			expect(document.activeElement?.tagName).toBe("OL");
		});

		it("keeps the list when they cannot be loaded and tries again", async () => {
			await open();
			await answer(expectLog(null, null), createPage(["2"], "first"));
			await clickOlder();
			await refuse(expectLog(null, null, "first"), 503);

			expect(readAlerts()).toEqual([
				"Die älteren Einträge konnten nicht geladen werden.",
			]);
			expect(readReasons()).toEqual(["2"]);

			await clickOlder();

			expect(readAlerts()).toEqual([]);

			await answer(expectLog(null, null, "first"), createPage(["1"]));

			expect(readReasons()).toEqual(["2", "1"]);
		});

		it("never appear below the changes of another filter", async () => {
			await open();
			await answer(expectLog(null, null), createPage(["2"], "first"));
			await clickOlder();
			const late = expectLog(null, null, "first");
			await choose(1, person.accountId);
			const newest = expectLog(null, person.accountId);
			await answer(newest, createPage(["other"], "third"));
			await answer(late, createPage(["late"], "second"));

			expect(readReasons()).toEqual(["other"]);

			await clickOlder();
			await answer(
				expectLog(null, person.accountId, "third"),
				createPage(["older"]),
			);

			expect(readReasons()).toEqual(["other", "older"]);
		});
	});
});
