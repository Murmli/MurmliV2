import type { Setting } from "./setting";
import {
	createDraft,
	describeRange,
	describeSeconds,
	describeText,
	formatValue,
	isInRange,
	parseValue,
	readDraft,
	type SettingDraft,
	type SettingKind,
} from "./setting-value";

const noDraft: SettingDraft = {
	number: "",
	days: "",
	hours: "",
	minutes: "",
	seconds: "",
	answer: "",
};

function createSetting(
	kind: SettingKind,
	minimum: string,
	maximum: string,
): Setting {
	return {
		name: "Example",
		kind,
		minimum,
		maximum,
		value: minimum,
		storedValue: minimum,
		isValid: true,
	};
}

describe("setting values", () => {
	it.each([
		["integer", "0", "0"],
		["integer", "1000000", "1.000.000"],
		["duration", "00:00:00", "0 Sekunden"],
		["duration", "00:00:01", "1 Sekunde"],
		["duration", "00:41:00", "41 Minuten"],
		["duration", "1.00:00:00", "1 Tag"],
		["duration", "3650.00:00:00", "3.650 Tage"],
		["duration", "2.03:04:05", "2 Tage, 3 Stunden, 4 Minuten und 5 Sekunden"],
		["duration", "00:01:00.5000000", "1 Minute und 0,5 Sekunden"],
		["duration", "00:00:00.0000001", "0,0000001 Sekunden"],
		[
			"duration",
			"10675199.02:48:05.4775807",
			"10.675.199 Tage, 2 Stunden, 48 Minuten und 5,4775807 Sekunden",
		],
		["boolean", "true", "Ja"],
		["boolean", "false", "Nein"],
	] as const)(
		"%s %s reads as %s and gets back to the text of the API, also through the form",
		(kind, text, readable) => {
			const value = parseValue(kind, text) as bigint;

			expect(describeText(kind, text)).toBe(readable);
			expect(formatValue(kind, value)).toBe(text);
			expect(readDraft(kind, createDraft(kind, text))).toBe(value);
		},
	);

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

	it.each([
		["1500", "1500"],
		[" 1.500 ", "1500"],
		["1.5", null],
		["0.500", null],
		["1,5", null],
		["-1", null],
		["1e3", null],
		["", null],
	])("the number entered as %j is read as %s", (number, expected) => {
		const value = readDraft("integer", { ...noDraft, number });

		expect(value === null ? null : formatValue("integer", value)).toBe(
			expected,
		);
	});

	it.each([
		[{ hours: "90" }, "3.18:00:00"],
		[{ days: "3.650", seconds: " 1 " }, "3650.00:00:01"],
		[{ minutes: "1", seconds: "0,25" }, "00:01:00.2500000"],
		[{ minutes: "0" }, "00:00:00"],
		[{ days: "1,5" }, null],
		[{ days: "1", minutes: "zwei" }, null],
		[{ seconds: "1,2,3" }, null],
		[{ seconds: "0,12345678" }, null],
		[{}, null],
	])("the duration entered as %j is read as %s", (entry, expected) => {
		const value = readDraft("duration", { ...noDraft, ...entry });

		expect(value === null ? null : formatValue("duration", value)).toBe(
			expected,
		);
	});

	it.each([
		["integer", "1", "1000", "1 bis 1.000"],
		["duration", "00:01:00", "365.00:00:00", "1 Minute bis 365 Tage"],
		["boolean", "false", "true", "Ja oder Nein"],
	] as const)(
		"the range of %s from %s to %s reads as %s",
		(kind, minimum, maximum, readable) => {
			expect(describeRange(createSetting(kind, minimum, maximum))).toBe(
				readable,
			);
		},
	);

	it.each([
		["integer", "9", "100", { number: "8" }, false],
		["integer", "9", "100", { number: "9" }, true],
		["integer", "9", "100", { number: "100" }, true],
		["integer", "9", "100", { number: "101" }, false],
		["duration", "00:01:00", "10.00:00:00", { seconds: "59" }, false],
		["duration", "00:01:00", "10.00:00:00", { seconds: "60" }, true],
		["duration", "00:01:00", "10.00:00:00", { days: "10" }, true],
		[
			"duration",
			"00:01:00",
			"10.00:00:00",
			{ days: "10", seconds: "0,1" },
			false,
		],
	] as const)(
		"%s from %s to %s with the entry %j is in range: %s",
		(kind, minimum, maximum, entry, expected) => {
			const value = readDraft(kind, { ...noDraft, ...entry }) as bigint;

			expect(isInRange(createSetting(kind, minimum, maximum), value)).toBe(
				expected,
			);
		},
	);

	it("seconds read as the largest units", () => {
		expect(describeSeconds(90)).toBe("1 Minute und 30 Sekunden");
	});
});
