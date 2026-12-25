import { describeDay, readAmount, readDraft } from "./credit-correction-value";

describe("readAmount", () => {
	it.each([
		["1", 1],
		[" 250 ", 250],
		["1.000", 1_000],
		["1.000.000", 1_000_000],
	])("reads %j as %i", (entry, amount) => {
		expect(readAmount(entry)).toBe(amount);
	});

	it.each([
		"",
		"0",
		"-5",
		"+5",
		"1,5",
		"1.5",
		"10.00",
		"1000001",
		"1.000.001",
		"zehn",
	])("refuses %j", (entry) => {
		expect(readAmount(entry)).toBeNull();
	});
});

describe("readDraft", () => {
	it("makes a deduction negative and trims the reason", () => {
		const entry = { amount: "1.500", reason: " Kulanz " };

		expect(readDraft({ ...entry, direction: "credit" })).toEqual({
			amount: 1500,
			reason: "Kulanz",
		});
		expect(readDraft({ ...entry, direction: "deduction" })).toEqual({
			amount: -1500,
			reason: "Kulanz",
		});
	});
});

describe("describeDay", () => {
	it("names the German day, not the one of the browser", () => {
		expect(describeDay(Date.parse("2026-02-28T23:30:00Z"))).toBe("01.03.2026");
		expect(describeDay(Date.parse("2026-06-30T21:59:00Z"))).toBe("30.06.2026");
	});
});
