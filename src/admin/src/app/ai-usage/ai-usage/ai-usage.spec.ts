import { Location } from "@angular/common";
import { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { RouterTestingHarness } from "@angular/router/testing";
import {
	apiOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../../testing/backend";
import {
	answer,
	click,
	fill,
	findButton,
	readAlerts,
	readText,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { AiUsageReport, AiUsageSum } from "../ai-usage-report";

describe("AiUsage", () => {
	const usageUrl = `${apiOrigin}/v1/admin/ai/usage`;
	const refusal =
		"Dieser Zeitraum ist nicht möglich. Gib beide Tage an, das Ende nicht vor dem Beginn und höchstens 366 Tage.";
	const none: AiUsageSum = {
		answers: 0,
		inputTokens: 0,
		outputTokens: 0,
		cost: 0,
		isCostComplete: true,
	};
	const some: AiUsageSum = {
		answers: 1200,
		inputTokens: 3_400_000,
		outputTokens: 56_000,
		cost: 12.34567,
		isCostComplete: true,
	};
	const withoutPrice: AiUsageSum = {
		...some,
		cost: null,
		isCostComplete: false,
	};
	const partlyPriced: AiUsageSum = { ...some, isCostComplete: false };
	const shownSums = ["1.200", "3.400.000", "56.000", "12,3457 $"];
	const shownZeros = ["0", "0", "0", "0,00 $"];
	// The clock of the device says 2020, only the answer knows that it is 2026
	const latest = createReport("2026-03-30", "2026-03-31", some);
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(() => {
		vi.useFakeTimers({ now: new Date(2020, 0, 1) });
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	/** All usage on the last of two days. */
	function createReport(
		from: string,
		to: string,
		sum: AiUsageSum,
		groups: AiUsageReport["groups"] = [],
	): AiUsageReport {
		return {
			from,
			to,
			total: sum,
			days: [
				{ day: from, sum: none, groups: [] },
				{ day: to, sum, groups },
			],
			groups,
		};
	}

	async function open(address: string): Promise<void> {
		const harness = await RouterTestingHarness.create(address);
		page = harness.fixture.nativeElement;
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
	}

	const expectLatest = () => backend.expectOne(usageUrl);

	const expectPeriod = (from: string, to: string) =>
		backend.expectOne(`${usageUrl}?from=${from}&to=${to}`);

	const findDates = () =>
		Array.from(page.querySelectorAll<HTMLInputElement>("input[type=date]"));

	async function enter(...days: string[]): Promise<void> {
		findDates().forEach((input, index) => {
			fill(input, days[index]);
		});
		await settle();
	}

	const readEntry = () => findDates().map((input) => input.value);

	const readRows = (table: number) =>
		Array.from(
			page.querySelectorAll("table")[table].querySelectorAll("tbody tr"),
			(row) => Array.from(row.children, readText),
		);

	const readSums = () => readTexts("dd");

	const readTotalCost = () => readTexts("dl > :last-child span");

	const readShownPeriod = () => readTexts("h2, h2 + p").slice(0, 2);

	const readMarkedChoices = () => readTexts("button[aria-pressed=true]");

	async function chooseMeasure(measure: string): Promise<void> {
		page.querySelector<HTMLInputElement>(`input[value=${measure}]`)?.click();
		await settle();
	}

	const readAddress = () => TestBed.inject(Router).url;

	it("starts with the period of the server and says which calls are missing", async () => {
		await open("/ki-verbrauch");

		expect(readTexts("[role=status]")).toEqual(["Der Verbrauch wird geladen."]);

		await answer(expectLatest(), latest);

		expect(readEntry()).toEqual(["2026-03-30", "2026-03-31"]);
		expect(readShownPeriod()).toEqual(["Summe", "30.03.2026 bis 31.03.2026"]);
		expect(readSums()).toEqual(shownSums);
		expect(readRows(0)).toEqual([
			["30.03.2026", ...shownZeros],
			["31.03.2026", ...shownSums],
		]);
		expect(page.textContent).toContain(
			"Aufrufe ohne lesbare Antwort, etwa nach einer Zeitüberschreitung, fehlen hier. Die Rechnung des Anbieters kann deshalb höher sein.",
		);
	});

	it("shows an action it does not know with its key", async () => {
		await open("/ki-verbrauch");
		await answer(
			expectLatest(),
			createReport("2026-03-30", "2026-03-31", some, [
				{
					model: "model-a",
					actionKind: "refineShoppingListItem",
					sum: {
						answers: 1000,
						inputTokens: 3_000_000,
						outputTokens: 50_000,
						cost: 12.3,
						isCostComplete: true,
					},
				},
				{
					model: "model-a",
					actionKind: "somethingNew",
					sum: {
						answers: 200,
						inputTokens: 400_000,
						outputTokens: 6000,
						cost: 0.04567,
						isCostComplete: true,
					},
				},
			]),
		);

		expect(readRows(0)).toEqual([
			["30.03.2026", ...shownZeros],
			["31.03.2026", ...shownSums],
			[
				"model-a, Bereinigen eines rohen Eintrags",
				"1.000",
				"3.000.000",
				"50.000",
				"12,30 $",
			],
			["model-a, somethingNew", "200", "400.000", "6.000", "0,0457 $"],
		]);
		expect(readRows(1)).toEqual([
			[
				"model-a",
				"Bereinigen eines rohen Eintrags",
				"1.000",
				"3.000.000",
				"50.000",
				"12,30 $",
			],
			["model-a", "somethingNew", "200", "400.000", "6.000", "0,0457 $"],
		]);
	});

	it("shows zeros instead of an error for a period without usage", async () => {
		await open("/ki-verbrauch");
		await answer(
			expectLatest(),
			createReport("2026-03-30", "2026-03-31", none),
		);

		expect(readSums()).toEqual(shownZeros);
		expect(readRows(1)).toEqual([["Kein Verbrauch in diesem Zeitraum."]]);
		expect(readAlerts()).toEqual([]);
	});

	it("draws the value the person chooses", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), latest);

		expect(readTexts("app-day-chart p")[0]).toBe("Höchster Tageswert 1.200");

		await chooseMeasure("outputTokens");

		expect(readTexts("app-day-chart p")).toEqual([
			"Höchster Tageswert 56.000",
			"Output-Tokens am 31.03.2026: 56.000",
		]);
	});

	it("marks costs as incomplete on every level and names the models without a price", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), {
			from: "2026-03-29",
			to: "2026-03-31",
			total: partlyPriced,
			days: [
				{
					day: "2026-03-29",
					sum: withoutPrice,
					groups: [
						{ model: "model-a", actionKind: "first", sum: withoutPrice },
						{ model: "model-a", actionKind: "second", sum: withoutPrice },
						{ model: "model-b", actionKind: "first", sum: withoutPrice },
					],
				},
				{
					day: "2026-03-30",
					sum: partlyPriced,
					groups: [
						{ model: "model-a", actionKind: "first", sum: some },
						{ model: "model-b", actionKind: "first", sum: withoutPrice },
					],
				},
				{
					day: "2026-03-31",
					sum: some,
					groups: [{ model: "model-a", actionKind: "first", sum: some }],
				},
			],
			groups: [
				{ model: "model-a", actionKind: "first", sum: partlyPriced },
				{ model: "model-a", actionKind: "second", sum: withoutPrice },
				{ model: "model-b", actionKind: "first", sum: withoutPrice },
			],
		} satisfies AiUsageReport);

		expect(readTotalCost()).toEqual(["12,3457 $", "unvollständig"]);
		expect(readTexts("li")).toEqual(["model-a an 1 Tag", "model-b an 2 Tagen"]);
		expect(page.querySelector("li")?.closest("div")?.textContent).toContain(
			"Die Kosten sind unvollständig",
		);
		expect(
			page.querySelector("section a[href='/ki-preise']")?.textContent,
		).toBe("Preise eintragen");
		expect(readRows(0).map((cells) => [cells[0], cells.at(-1)])).toEqual([
			["29.03.2026", "Preis fehlt"],
			["model-a, first", "Preis fehlt"],
			["model-a, second", "Preis fehlt"],
			["model-b, first", "Preis fehlt"],
			["30.03.2026", "12,3457 $ (unvollständig)"],
			["model-a, first", "12,3457 $"],
			["model-b, first", "Preis fehlt"],
			["31.03.2026", "12,3457 $"],
			["model-a, first", "12,3457 $"],
		]);
		expect(readRows(1).map((cells) => cells.at(-1))).toEqual([
			"12,3457 $ (unvollständig)",
			"Preis fehlt",
			"Preis fehlt",
		]);

		await chooseMeasure("cost");

		expect(readTexts("app-day-chart p")).toEqual([
			"Höchster Tageswert 12,3457 $ (unvollständig)",
			"Kosten am 31.03.2026: 12,3457 $",
			"Tage mit unvollständigem Wert",
		]);

		await chooseMeasure("answers");

		expect(readTexts("app-day-chart p")[0]).toBe("Höchster Tageswert 1.200");
	});

	it("shows no costs of 0 when nothing has a price", async () => {
		await open("/ki-verbrauch");
		await answer(
			expectLatest(),
			createReport("2026-03-30", "2026-03-31", withoutPrice, [
				{ model: "model-a", actionKind: "first", sum: withoutPrice },
			]),
		);
		await chooseMeasure("cost");

		expect(readTotalCost()).toEqual(["Preis fehlt"]);
		expect(readRows(0).map((cells) => cells.at(-1))).toEqual([
			"0,00 $",
			"Preis fehlt",
			"Preis fehlt",
		]);
		expect(readRows(1)[0].at(-1)).toBe("Preis fehlt");
		expect(readTexts("app-day-chart p").slice(0, 2)).toEqual([
			"Höchster Tageswert Preis fehlt",
			"Kosten am 31.03.2026: Preis fehlt",
		]);
	});

	it("says nothing about missing prices when the costs are complete", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), latest);

		expect(readTexts("li")).toEqual([]);
		expect(page.textContent).not.toContain("unvollständig");
	});

	it("puts the entered period into the address and follows the way back", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), latest);
		await enter("2026-01-01", "2026-01-02");
		await click("Anzeigen");
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", none),
		);

		expect(readAddress()).toBe("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		expect(readSums()).toEqual(shownZeros);

		TestBed.inject(Router).setUpLocationChangeListener();
		TestBed.inject(Location).back();
		await settle();

		expect(readAddress()).toBe("/ki-verbrauch");
		expect(readEntry()).toEqual(["2026-03-30", "2026-03-31"]);
		expect(readSums()).toEqual(shownSums);
	});

	it("shows the period of the address and counts a quick choice back from the day the server calls today", async () => {
		await open("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", some),
		);

		expect(readEntry()).toEqual(["2026-01-01", "2026-01-02"]);
		expect(readSums()).toEqual(shownSums);

		await click("Letzte 7 Tage");

		expect(readAddress()).toBe("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");

		await answer(expectLatest(), latest);
		await click("Letzte 7 Tage");
		await answer(
			expectPeriod("2026-03-25", "2026-03-31"),
			createReport("2026-03-25", "2026-03-31", none),
		);

		expect(readAddress()).toBe("/ki-verbrauch?von=2026-03-25&bis=2026-03-31");
		expect(readEntry()).toEqual(["2026-03-25", "2026-03-31"]);

		await enter("2026-03-01", "2026-03-31");
		await click("Letzte 7 Tage");

		expect(readEntry()).toEqual(["2026-03-25", "2026-03-31"]);
	});

	it("marks the quick choice whose period is shown and none for any other period", async () => {
		await open("/ki-verbrauch");
		await answer(
			expectLatest(),
			createReport("2026-03-02", "2026-03-31", some),
		);

		expect(readMarkedChoices()).toEqual(["Letzte 30 Tage"]);

		await click("Letzte 7 Tage");
		expectPeriod("2026-03-25", "2026-03-31");

		expect(readMarkedChoices()).toEqual(["Letzte 7 Tage"]);

		await enter("2026-03-26", "2026-03-31");

		expect(readMarkedChoices()).toEqual(["Letzte 7 Tage"]);

		await click("Anzeigen");
		expectPeriod("2026-03-26", "2026-03-31");

		expect(readMarkedChoices()).toEqual([]);

		await enter("2026-03-25", "2026-03-30");
		await click("Anzeigen");
		expectPeriod("2026-03-25", "2026-03-30");

		expect(readMarkedChoices()).toEqual([]);
	});

	it("completes a half-cleared date when the quick choice keeps its day", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), latest);
		const [, last] = findDates();
		Object.defineProperty(last, "validity", { value: { badInput: true } });
		fill(last, "");
		await settle();
		await click("Letzte 7 Tage");
		await answer(
			expectPeriod("2026-03-25", "2026-03-31"),
			createReport("2026-03-25", "2026-03-31", none),
		);

		expect(readEntry()).toEqual(["2026-03-25", "2026-03-31"]);
	});

	it.each([
		["", "2026-01-02"],
		["2026-01-03", "2026-01-02"],
		["2025-01-01", "2026-01-02"],
	])(
		"sends nothing for the entry from '%s' to '%s' and explains the limits until it changes",
		async (from, to) => {
			await open("/ki-verbrauch");
			await answer(expectLatest(), latest);
			await enter(from, to);

			expect(readAlerts()).toEqual([]);

			await click("Anzeigen");

			expect(readAlerts()).toEqual([refusal]);
			expect(readAddress()).toBe("/ki-verbrauch");
			expect(readSums()).toEqual(shownSums);

			await enter("2026-01-01", to);

			expect(readAlerts()).toEqual([]);
		},
	);

	it.each([
		["?von=2026-01-03&bis=2026-01-02"],
		["?von=2026-01-03"],
		["?von=gestern&bis=heute"],
	])(
		"sends nothing for the address %s and explains the limits",
		async (query) => {
			await open(`/ki-verbrauch${query}`);
			await answer(expectLatest(), latest);

			expect(readAlerts()).toEqual([refusal]);
			expect(readSums()).toEqual([]);

			await click("Letzte 7 Tage");
			await answer(
				expectPeriod("2026-03-25", "2026-03-31"),
				createReport("2026-03-25", "2026-03-31", some),
			);

			expect(readAlerts()).toEqual([]);
		},
	);

	it("explains the limits also when only the server refuses the period", async () => {
		await open("/ki-verbrauch?von=9999-12-30&bis=9999-12-31");
		await answer(expectLatest(), latest);
		await refuse(expectPeriod("9999-12-30", "9999-12-31"), 400);

		expect(readAlerts()).toEqual([refusal]);
		expect(readEntry()).toEqual(["9999-12-30", "9999-12-31"]);
	});

	it("offers a retry when the usage cannot be loaded and does not lose the focus", async () => {
		await open("/ki-verbrauch");
		await refuse(expectLatest(), 503);

		expect(readAlerts()).toEqual([
			"Der Verbrauch konnte nicht geladen werden.",
		]);

		findButton("Erneut versuchen").focus();
		await click("Erneut versuchen");
		await answer(expectLatest(), latest);

		expect(readSums()).toEqual(shownSums);
		expect(document.activeElement?.textContent).toBe("Verbrauch der KI");
	});

	it("loads both answers again after an outage", async () => {
		await open("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		await refuse(expectLatest(), 503);
		await refuse(expectPeriod("2026-01-01", "2026-01-02"), 503);

		expect(readAlerts()).toEqual([
			"Der Verbrauch konnte nicht geladen werden.",
		]);

		await click("Erneut versuchen");
		await answer(expectLatest(), latest);
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", some),
		);

		expect(readAlerts()).toEqual([]);
		expect(readSums()).toEqual(shownSums);
	});

	it("keeps the usage of the address when only the quick choices cannot be loaded", async () => {
		await open("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		await refuse(expectLatest(), 503);
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", some),
		);

		expect(readAlerts()).toEqual([
			"Die Schnellauswahl konnte nicht geladen werden.",
		]);
		expect(readSums()).toEqual(shownSums);

		await click("Schnellauswahl erneut laden");
		await answer(expectLatest(), latest);
		await click("Letzte 90 Tage");

		expectPeriod("2026-01-01", "2026-03-31");
	});

	it("says that it loads the quick choices again, sends nothing twice and reports another failure", async () => {
		await open("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		await refuse(expectLatest(), 503);
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", some),
		);
		const button = findButton("Schnellauswahl erneut laden");
		button.focus();
		await click("Schnellauswahl erneut laden");
		await click("Schnellauswahl erneut laden");

		expect(readTexts("[role=status]")).toEqual([
			"Die Schnellauswahl wird geladen.",
		]);
		expect(readAlerts()).toEqual([]);

		await refuse(expectLatest(), 503);

		expect(readTexts("[role=status]")).toEqual([]);
		expect(readAlerts()).toEqual([
			"Die Schnellauswahl konnte nicht geladen werden.",
		]);
		expect(document.activeElement).toBe(button);

		await click("Schnellauswahl erneut laden");
		await answer(expectLatest(), latest);

		expect(document.activeElement).toBe(findButton("Letzte 7 Tage"));
	});

	it("never replaces a newer period with the late answer for an older one", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), latest);
		await enter("2026-01-01", "2026-01-02");
		await click("Anzeigen");
		const older = expectPeriod("2026-01-01", "2026-01-02");
		await enter("2026-02-01", "2026-02-02");
		await click("Anzeigen");
		await answer(
			expectPeriod("2026-02-01", "2026-02-02"),
			createReport("2026-02-01", "2026-02-02", some),
		);

		expect(older.cancelled).toBe(true);
		expect(readShownPeriod()).toEqual(["Summe", "01.02.2026 bis 02.02.2026"]);
		expect(readSums()).toEqual(shownSums);
	});
});
