import { createPeriod, isPeriodAllowed } from "./period";

describe("Period", () => {
	it.each([
		["a single day", "2026-02-28", "2026-02-28", true],
		["366 days", "2026-01-01", "2027-01-01", true],
		["367 days", "2026-01-01", "2027-01-02", false],
		["an end before the start", "2026-03-02", "2026-03-01", false],
		["no start", "", "2026-03-01", false],
		["no end", "2026-03-01", "", false],
		["a day the calendar does not have", "2026-02-30", "2026-03-05", false],
		["a day in another format", "03/01/2026", "2026-03-05", false],
	])("with %s is allowed: from %s to %s, %s", (_, from, to, isAllowed) => {
		expect(isPeriodAllowed({ from, to })).toBe(isAllowed);
	});

	it.each([
		[7, "2026-03-24"],
		[30, "2026-03-01"],
		[90, "2025-12-31"],
	])(
		"of the last %i days includes the last day itself, also across a clock change",
		(dayCount, from) => {
			expect(createPeriod("2026-03-30", dayCount)).toEqual({
				from,
				to: "2026-03-30",
			});
		},
	);
});
