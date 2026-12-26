import type { Setting } from "./setting";

export type SettingKind = "integer" | "duration" | "boolean";

/** What a person enters, each kind uses only its own fields. */
export interface SettingDraft {
	readonly number: string;
	readonly days: string;
	readonly hours: string;
	readonly minutes: string;
	readonly seconds: string;
	readonly answer: string;
}

// The resolution of .NET, so no fraction of a second gets lost
const ticksPerSecond = 10_000_000n;
const ticksPerMinute = 60n * ticksPerSecond;
const ticksPerHour = 60n * ticksPerMinute;
const ticksPerDay = 24n * ticksPerHour;
const fractionDigits = 7;

const emptyDraft: SettingDraft = {
	number: "",
	days: "",
	hours: "",
	minutes: "",
	seconds: "",
	answer: "",
};

const numberFormat = new Intl.NumberFormat("de-DE");
const listFormat = new Intl.ListFormat("de-DE");
const dayFormat = createUnitFormat("day");
const hourFormat = createUnitFormat("hour");
const minuteFormat = createUnitFormat("minute");
const secondFormat = createUnitFormat("second");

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

export function formatValue(kind: SettingKind, value: bigint): string {
	switch (kind) {
		case "integer":
			return value.toString();
		case "duration":
			return formatDuration(value);
		case "boolean":
			return value === 1n ? "true" : "false";
	}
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

export function describeSeconds(seconds: number): string {
	return describeDuration(BigInt(seconds) * ticksPerSecond);
}

export function describeRange({ kind, minimum, maximum }: Setting): string {
	return kind === "boolean"
		? "Ja oder Nein"
		: `${describeText(kind, minimum)} bis ${describeText(kind, maximum)}`;
}

export function isInRange(
	{ kind, minimum, maximum }: Setting,
	value: bigint,
): boolean {
	const lowest = parseValue(kind, minimum);
	const highest = parseValue(kind, maximum);
	return (
		(lowest === null || value >= lowest) &&
		(highest === null || value <= highest)
	);
}

export function createDraft(kind: SettingKind, text: string): SettingDraft {
	switch (kind) {
		case "integer":
			return { ...emptyDraft, number: text };
		case "duration":
			return createDurationDraft(parseDuration(text) ?? 0n);
		case "boolean":
			return { ...emptyDraft, answer: text };
	}
}

/** Null as long as the entry is no value of this kind. */
export function readDraft(
	kind: SettingKind,
	draft: SettingDraft,
): bigint | null {
	switch (kind) {
		case "integer":
			return readWholeNumber(draft.number);
		case "duration":
			return readDurationDraft(draft);
		case "boolean":
			return parseValue(kind, draft.answer);
	}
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

function formatDuration(ticks: bigint): string {
	const { days, hours, minutes, seconds, fraction } = splitDuration(ticks);
	const time = [hours, minutes, seconds]
		.map((part) => part.toString().padStart(2, "0"))
		.join(":");
	return `${days > 0n ? `${days}.` : ""}${time}${fraction && `.${fraction}`}`;
}

function describeDuration(ticks: bigint): string {
	const { days, hours, minutes, seconds, fraction } = splitDuration(ticks);
	return listFormat.format(
		[
			days > 0n && dayFormat.format(days),
			hours > 0n && hourFormat.format(hours),
			minutes > 0n && minuteFormat.format(minutes),
			(ticks % ticksPerMinute > 0n || ticks === 0n) &&
				secondFormat.format(Number(`${seconds}.${fraction}`)),
		].filter((part) => part !== false),
	);
}

function createDurationDraft(ticks: bigint): SettingDraft {
	const { days, hours, minutes, seconds, fraction } = splitDuration(ticks);
	return {
		...emptyDraft,
		days: days.toString(),
		hours: hours.toString(),
		minutes: minutes.toString(),
		seconds: `${seconds}${fraction && `,${fraction.replace(/0+$/, "")}`}`,
	};
}

function readDurationDraft(draft: SettingDraft): bigint | null {
	const { days, hours, minutes, seconds } = draft;
	if ([days, hours, minutes, seconds].every((part) => part.trim() === "")) {
		return null;
	}
	const [, wholeSeconds, fraction = ""] =
		/^(.*?)(?:,(\d{1,7}))?$/.exec(seconds.trim()) ?? [];
	return [
		readAmount(days, ticksPerDay),
		readAmount(hours, ticksPerHour),
		readAmount(minutes, ticksPerMinute),
		readAmount(wholeSeconds, ticksPerSecond),
		parseFraction(fraction),
	].reduce(
		(sum, part) => (sum === null || part === null ? null : sum + part),
		0n,
	);
}

function readAmount(text: string, unit: bigint): bigint | null {
	const amount = text.trim() === "" ? 0n : readWholeNumber(text);
	return amount === null ? null : amount * unit;
}

// Also as the page shows it, 1.000 must never become 1
function readWholeNumber(text: string): bigint | null {
	const digits = text.trim();
	return /^(?:\d+|[1-9]\d{0,2}(?:\.\d{3})+)$/.test(digits)
		? BigInt(digits.replaceAll(".", ""))
		: null;
}

function splitDuration(ticks: bigint) {
	const fraction = ticks % ticksPerSecond;
	return {
		days: ticks / ticksPerDay,
		hours: (ticks % ticksPerDay) / ticksPerHour,
		minutes: (ticks % ticksPerHour) / ticksPerMinute,
		seconds: (ticks % ticksPerMinute) / ticksPerSecond,
		fraction:
			fraction === 0n ? "" : fraction.toString().padStart(fractionDigits, "0"),
	};
}

function parseFraction(digits: string): bigint {
	return BigInt(digits.padEnd(fractionDigits, "0"));
}

function createUnitFormat(unit: string): Intl.NumberFormat {
	return new Intl.NumberFormat("de-DE", {
		style: "unit",
		unit,
		unitDisplay: "long",
		maximumFractionDigits: fractionDigits,
	});
}
