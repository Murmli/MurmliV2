import { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import {
	apiOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../../testing/backend";
import {
	answer,
	click,
	findButton,
	findLink,
	readAlerts,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { AiUsageReport, AiUsageSum } from "../ai-usage-report";
import { AiUsageSummary } from "./ai-usage-summary";

describe("AiUsageSummary", () => {
	const usageUrl = `${apiOrigin}/v1/admin/ai/usage`;
	const none: AiUsageSum = {
		answers: 0,
		inputTokens: 0,
		outputTokens: 0,
		cost: 0,
		isCostComplete: true,
	};
	const some: AiUsageSum = { ...none, answers: 1200, cost: 12.34567 };
	const unpriced: AiUsageSum = { ...some, cost: null, isCostComplete: false };
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		page = TestBed.createComponent(AiUsageSummary).nativeElement;
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	/** Each sum belongs to a model, the last list to today. */
	const show = (total: AiUsageSum, ...days: Record<string, AiUsageSum>[]) =>
		answer(backend.expectOne(usageUrl), {
			from: "2026-03-01",
			to: `2026-03-0${days.length}`,
			total,
			days: days.map((sums, index) => ({
				day: `2026-03-0${index + 1}`,
				sum: Object.values(sums)[0] ?? none,
				groups: Object.entries(sums).map(([model, sum]) => ({
					model,
					actionKind: "refineShoppingListItem",
					sum,
				})),
			})),
			groups: [],
		} satisfies AiUsageReport);

	const readCard = (index: number) =>
		readTexts("h2, p, li", page.querySelectorAll("section")[index]);

	it("shows the costs and answers of the whole period and of today", async () => {
		await show(
			{ ...some, answers: 1234, cost: 13.5 },
			{ "model-a": some },
			{ "model-a": { ...some, answers: 34, cost: 1.15433 } },
		);

		expect(readCard(0)).toEqual([
			"KI-Kosten im Verbrauch der KI, letzte 2 Tage",
			"13,50 $",
			"Heute bisher: 1,1543 $",
		]);
		expect(readCard(1)).toEqual([
			"KI-Antworten im Verbrauch der KI, letzte 2 Tage",
			"1.234",
			"Heute bisher: 34",
		]);
		expect(readCard(2)).toEqual([
			"KI-Kosten je Tag",
			"01.03.2026 bis 02.03.2026",
			"Höchster Tageswert 12,3457 $",
			"Kosten am 02.03.2026: 1,1543 $",
		]);
	});

	it("names the models without a price and links the prices", async () => {
		await show(
			{ ...some, isCostComplete: false },
			{ "model-a": some, "model-b": unpriced },
			{ "model-b": unpriced, "model-c": unpriced },
		);

		expect(readTexts("section:first-of-type p > span")).toEqual([
			"12,3457 $",
			"unvollständig",
		]);
		expect(readCard(0).slice(2)).toEqual([
			"Heute bisher: Preis fehlt",
			"Preis fehlt für model-b an 2 Tagen",
			"Preis fehlt für model-c an 1 Tag",
		]);
		expect(findLink("Preise eintragen").getAttribute("href")).toBe(
			"/ki-preise",
		);
	});

	it("never calls the costs 0 or incomplete when no answer has a price", async () => {
		await show(unpriced, { "model-a": unpriced });

		expect(readCard(0)[1]).toBe("Preis fehlt");
	});

	it("shows zeros and a sentence instead of an empty chart without usage", async () => {
		await show(none, {}, {});

		expect(readCard(0).slice(1)).toEqual(["0,00 $", "Heute bisher: 0,00 $"]);
		expect(readCard(1).slice(1)).toEqual(["0", "Heute bisher: 0"]);
		expect(readCard(2).slice(2)).toEqual([
			"Kein Verbrauch in diesem Zeitraum.",
		]);
	});

	it("keeps the focus on the retry until the usage is there, then moves it to the first card", async () => {
		await refuse(backend.expectOne(usageUrl), 503);
		const retry = findButton("Verbrauch erneut laden");
		retry.focus();
		await click("Verbrauch erneut laden");

		expect(readAlerts()).toEqual([]);
		expect(readTexts("[role=status]")).toEqual(["Der Verbrauch wird geladen."]);
		expect(document.activeElement).toBe(retry);

		await show(some, { "model-a": some });

		expect(document.activeElement).toBe(
			findLink("KI-Kosten im Verbrauch der KI"),
		);
	});
});
