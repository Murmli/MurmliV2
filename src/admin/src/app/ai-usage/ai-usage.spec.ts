import { Location } from "@angular/common";
import {
	HttpTestingController,
	type TestRequest,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { RouterTestingHarness } from "@angular/router/testing";
import {
	apiOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../testing/backend";
import type { AiUsageReport, AiUsageSum } from "./ai-usage-report";

describe("AiUsage", () => {
	const usageUrl = `${apiOrigin}/v1/admin/ai/usage`;
	const refusal =
		"Dieser Zeitraum ist nicht möglich. Gib beide Tage an, das Ende nicht vor dem Beginn und höchstens 366 Tage.";
	const none: AiUsageSum = { answers: 0, inputTokens: 0, outputTokens: 0 };
	const some: AiUsageSum = {
		answers: 1200,
		inputTokens: 3_400_000,
		outputTokens: 56_000,
	};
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
		page.remove();
		vi.useRealTimers();
		backend.verify({ ignoreCancelled: true });
	});

	// Longer than a frame, in which Angular renders
	const settle = () => vi.advanceTimersByTimeAsync(20);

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
		document.body.append(page);
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
	}

	const expectLatest = () => backend.expectOne(usageUrl);

	const expectPeriod = (from: string, to: string) =>
		backend.expectOne(`${usageUrl}?from=${from}&to=${to}`);

	async function answer(
		call: TestRequest,
		report: AiUsageReport,
	): Promise<void> {
		call.flush(report);
		await settle();
	}

	async function refuse(call: TestRequest, status: number): Promise<void> {
		call.flush(null, { status, statusText: "Refused" });
		await settle();
	}

	async function click(label: string): Promise<void> {
		const button = Array.from(page.querySelectorAll("button")).find(
			(candidate) => candidate.textContent === label,
		);
		if (!button) {
			throw new Error(`There is no button ${label}`);
		}
		button.click();
		await settle();
	}

	const findDates = () =>
		Array.from(page.querySelectorAll<HTMLInputElement>("input[type=date]"));

	async function enter(...days: string[]): Promise<void> {
		findDates().forEach((input, index) => {
			input.value = days[index];
			input.dispatchEvent(new Event("input"));
		});
		await settle();
	}

	const readEntry = () => findDates().map((input) => input.value);

	const readTexts = (selector: string) =>
		Array.from(page.querySelectorAll(selector), (element) =>
			element.textContent?.replaceAll(/\s+/g, " ").trim(),
		);

	const readRows = (table: number) =>
		Array.from(
			page.querySelectorAll("table")[table].querySelectorAll("tbody tr"),
			(row) => Array.from(row.children, (cell) => cell.textContent),
		);

	const readSums = () => readTexts("dd");

	const readAddress = () => TestBed.inject(Router).url;

	it("starts with the period of the server and says which calls are missing", async () => {
		await open("/ki-verbrauch");

		expect(readTexts("[role=status]")).toEqual(["Der Verbrauch wird geladen."]);

		await answer(expectLatest(), latest);

		expect(readEntry()).toEqual(["2026-03-30", "2026-03-31"]);
		expect(readTexts("h2")[0]).toBe("Summe vom 30.03.2026 bis 31.03.2026");
		expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);
		expect(readRows(0)).toEqual([
			["30.03.2026", "0", "0", "0"],
			["31.03.2026", "1.200", "3.400.000", "56.000"],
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
					sum: { answers: 1000, inputTokens: 3_000_000, outputTokens: 50_000 },
				},
				{
					model: "model-a",
					actionKind: "somethingNew",
					sum: { answers: 200, inputTokens: 400_000, outputTokens: 6000 },
				},
			]),
		);

		expect(readRows(0)).toEqual([
			["30.03.2026", "0", "0", "0"],
			["31.03.2026", "1.200", "3.400.000", "56.000"],
			[
				"model-a, Bereinigen eines rohen Eintrags",
				"1.000",
				"3.000.000",
				"50.000",
			],
			["model-a, somethingNew", "200", "400.000", "6.000"],
		]);
		expect(readRows(1)).toEqual([
			[
				"model-a",
				"Bereinigen eines rohen Eintrags",
				"1.000",
				"3.000.000",
				"50.000",
			],
			["model-a", "somethingNew", "200", "400.000", "6.000"],
		]);
	});

	it("shows zeros instead of an error for a period without usage", async () => {
		await open("/ki-verbrauch");
		await answer(
			expectLatest(),
			createReport("2026-03-30", "2026-03-31", none),
		);

		expect(readSums()).toEqual(["0", "0", "0"]);
		expect(readRows(1)).toEqual([["Kein Verbrauch in diesem Zeitraum."]]);
		expect(readTexts("[role=alert]")).toEqual([]);
	});

	it("draws the value the person chooses", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), latest);

		expect(readTexts("app-day-chart p")[0]).toBe("Höchster Tageswert 1.200");

		page.querySelector<HTMLInputElement>("input[value=outputTokens]")?.click();
		await settle();

		expect(readTexts("app-day-chart p")).toEqual([
			"Höchster Tageswert 56.000",
			"Output-Tokens am 31.03.2026: 56.000",
		]);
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
		expect(readSums()).toEqual(["0", "0", "0"]);

		TestBed.inject(Router).setUpLocationChangeListener();
		TestBed.inject(Location).back();
		await settle();

		expect(readAddress()).toBe("/ki-verbrauch");
		expect(readEntry()).toEqual(["2026-03-30", "2026-03-31"]);
		expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);
	});

	it("shows the period of the address and counts a quick choice back from the day the server calls today", async () => {
		await open("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", some),
		);

		expect(readEntry()).toEqual(["2026-01-01", "2026-01-02"]);
		expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);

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

	it("completes a half-cleared date when the quick choice keeps its day", async () => {
		await open("/ki-verbrauch");
		await answer(expectLatest(), latest);
		const [, last] = findDates();
		Object.defineProperty(last, "validity", { value: { badInput: true } });
		last.value = "";
		last.dispatchEvent(new Event("input"));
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

			expect(readTexts("[role=alert]")).toEqual([]);

			await click("Anzeigen");

			expect(readTexts("[role=alert]")).toEqual([refusal]);
			expect(readAddress()).toBe("/ki-verbrauch");
			expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);

			await enter("2026-01-01", to);

			expect(readTexts("[role=alert]")).toEqual([]);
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

			expect(readTexts("[role=alert]")).toEqual([refusal]);
			expect(readSums()).toEqual([]);

			await click("Letzte 7 Tage");
			await answer(
				expectPeriod("2026-03-25", "2026-03-31"),
				createReport("2026-03-25", "2026-03-31", some),
			);

			expect(readTexts("[role=alert]")).toEqual([]);
		},
	);

	it("explains the limits also when only the server refuses the period", async () => {
		await open("/ki-verbrauch?von=9999-12-30&bis=9999-12-31");
		await answer(expectLatest(), latest);
		await refuse(expectPeriod("9999-12-30", "9999-12-31"), 400);

		expect(readTexts("[role=alert]")).toEqual([refusal]);
		expect(readEntry()).toEqual(["9999-12-30", "9999-12-31"]);
	});

	it("offers a retry when the usage cannot be loaded", async () => {
		await open("/ki-verbrauch");
		await refuse(expectLatest(), 503);

		expect(readTexts("[role=alert]")).toEqual([
			"Der Verbrauch konnte nicht geladen werden.",
		]);

		await click("Erneut versuchen");
		await answer(expectLatest(), latest);

		expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);
	});

	it("loads both answers again after an outage", async () => {
		await open("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		await refuse(expectLatest(), 503);
		await refuse(expectPeriod("2026-01-01", "2026-01-02"), 503);

		expect(readTexts("[role=alert]")).toEqual([
			"Der Verbrauch konnte nicht geladen werden.",
		]);

		await click("Erneut versuchen");
		await answer(expectLatest(), latest);
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", some),
		);

		expect(readTexts("[role=alert]")).toEqual([]);
		expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);
	});

	it("keeps the usage of the address when only the quick choices cannot be loaded", async () => {
		await open("/ki-verbrauch?von=2026-01-01&bis=2026-01-02");
		await refuse(expectLatest(), 503);
		await answer(
			expectPeriod("2026-01-01", "2026-01-02"),
			createReport("2026-01-01", "2026-01-02", some),
		);

		expect(readTexts("[role=alert]")).toEqual([
			"Die Schnellauswahl konnte nicht geladen werden.",
		]);
		expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);

		await click("Schnellauswahl erneut laden");
		await answer(expectLatest(), latest);
		await click("Letzte 90 Tage");

		expectPeriod("2026-01-01", "2026-03-31");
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
		if (!older.cancelled) {
			await answer(older, createReport("2026-01-01", "2026-01-02", none));
		}

		expect(readTexts("h2")[0]).toBe("Summe vom 01.02.2026 bis 02.02.2026");
		expect(readSums()).toEqual(["1.200", "3.400.000", "56.000"]);
	});
});
