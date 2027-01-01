import { describeText } from "./setting-value-text";

describe("describeText", () => {
	it.each([
		["integer", "12a"],
		["integer", "-5"],
		["duration", "25:00:00"],
		["duration", "bald"],
		["boolean", "vielleicht"],
	] as const)("%s text %s from the database stays as it is", (kind, text) => {
		expect(describeText(kind, text)).toBe(`„${text}“`);
	});

	it("a duration without colons counts as days, like in .NET", () => {
		expect(describeText("duration", "7")).toBe("7 Tage");
	});
});
