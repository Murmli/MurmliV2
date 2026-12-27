import { readAmount, readDraft } from "./ai-model-price-value";

describe("readAmount", () => {
	it.each([
		["12,5", "12.5"],
		["12.5", "12.5"],
		["12,", "12"],
		["12.", "12"],
		["0", "0"],
		["0,7", "0.7"],
		["0.777", "0.777"],
		["1,230", "1.23"],
		["007", "7"],
		[" 3,000001 ", "3.000001"],
		["0,000001", "0.000001"],
		["123456,654321", "123456.654321"],
	])("sends the entry '%s' as exactly %s", (entry, json) => {
		expect(JSON.stringify(readAmount(entry))).toBe(json);
	});

	it.each([
		["", "unreadable"],
		[" ", "unreadable"],
		["viel", "unreadable"],
		[",", "unreadable"],
		["12,,", "unreadable"],
		["1,5,", "unreadable"],
		["1e3", "unreadable"],
		["12 $", "unreadable"],
		["-1", "negative"],
		["-0,5", "negative"],
		["1.234", "ambiguous"],
		["1.234.567", "ambiguous"],
		["1.234,", "ambiguous"],
		["1.234,5", "ambiguous"],
		["0,1234567", "too-precise"],
		["1,0000000", "too-precise"],
	])("refuses the entry '%s' as %s", (entry, reason) => {
		expect(readAmount(entry)).toBe(reason);
	});
});

describe("readDraft", () => {
	it.each(["", "0026-12-01", "12026-01-01"])(
		"reads no price from the day '%s'",
		(day) => {
			expect(
				readDraft({
					model: "model-a",
					validFrom: day,
					input: "77",
					output: "88",
				}),
			).toBeNull();
		},
	);
});
