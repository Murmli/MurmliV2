import { describeState, readAmount, readDraft } from "./ai-model-price-value";

describe("readAmount", () => {
	it.each([
		["12,5", "12.5"],
		["12.5", "12.5"],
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
		["12,", "unreadable"],
		["1e3", "unreadable"],
		["12 $", "unreadable"],
		["-1", "negative"],
		["-0,5", "negative"],
		["1.234", "ambiguous"],
		["1.234.567", "ambiguous"],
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

describe("describeState", () => {
	it("shows every decimal of a price", () => {
		expect(
			describeState({
				validFrom: "2026-03-01",
				inputPerMillionTokens: 0.000001,
				outputPerMillionTokens: 1234.5,
			}).replaceAll("\u00a0", " "),
		).toBe(
			"ab 01.03.2026: Input 0,000001 $, Output 1.234,50 $ je Million Tokens",
		);
	});
});
