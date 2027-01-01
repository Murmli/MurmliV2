import {
	describeDuration,
	fractionDigits,
	ticksPerDay,
	ticksPerHour,
	ticksPerMinute,
	ticksPerSecond,
} from "./duration";

export type SettingKind = "integer" | "duration" | "boolean";

const numberFormat = new Intl.NumberFormat("de-DE");

/** The number itself, the ticks of a duration, 1 or 0 for a boolean. Null for text that is no value of this kind. */
export function parseValue(kind: SettingKind, text: string): bigint | null {
	switch (kind) {
		case "integer":
			return /^\d+$/.test(text) ? BigInt(text) : null;
		case "duration":
			return parseDuration(text);
		case "boolean":
			return text === "true" ? 1n : text === "false" ? 0n : null;
	}
}

export function parseFraction(digits: string): bigint {
	return BigInt(digits.padEnd(fractionDigits, "0"));
}

export function describeValue(kind: SettingKind, value: bigint): string {
	switch (kind) {
		case "integer":
			return numberFormat.format(value);
		case "duration":
			return describeDuration(value);
		case "boolean":
			return value === 1n ? "Ja" : "Nein";
	}
}

/** Text that is no value of this kind stays as it is, in quotation marks. */
export function describeText(kind: SettingKind, text: string): string {
	const value = parseValue(kind, text);
	return value === null ? `„${text}“` : describeValue(kind, value);
}

/** The kind is null for a setting the server no longer knows, the text where nothing was stored. */
export function describeStoredText(
	kind: SettingKind | null,
	text: string | null,
): string {
	if (text === null) {
		return "kein Eintrag";
	}
	return kind === null ? `„${text}“` : describeText(kind, text);
}

function parseDuration(text: string): bigint | null {
	// .NET reads a number alone as days
	if (/^\d+$/.test(text)) {
		return BigInt(text) * ticksPerDay;
	}
	const match =
		/^(?:(\d+)\.)?([01]\d|2[0-3]):([0-5]\d):([0-5]\d)(?:\.(\d{1,7}))?$/.exec(
			text,
		);
	if (match === null) {
		return null;
	}
	const [, days = "0", hours, minutes, seconds, fraction = ""] = match;
	return (
		BigInt(days) * ticksPerDay +
		BigInt(hours) * ticksPerHour +
		BigInt(minutes) * ticksPerMinute +
		BigInt(seconds) * ticksPerSecond +
		parseFraction(fraction)
	);
}
