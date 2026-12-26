import type { AiUsageReport } from "./ai-usage-report";

/** The number of days on which each model had answers but no price. */
export function findMissingPrices(days: AiUsageReport["days"]) {
	const dayCounts = new Map<string, number>();
	for (const { groups } of days) {
		const unpriced = groups.filter(({ sum }) => !sum.isCostComplete);
		for (const model of new Set(unpriced.map(({ model }) => model))) {
			dayCounts.set(model, (dayCounts.get(model) ?? 0) + 1);
		}
	}
	return Array.from(dayCounts, ([model, dayCount]) => ({ model, dayCount }));
}
