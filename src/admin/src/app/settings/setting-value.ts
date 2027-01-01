import {
	parseFraction,
	splitDuration,
	ticksPerDay,
	ticksPerHour,
	ticksPerMinute,
	ticksPerSecond,
} from "../shared/duration";
import {
	describeText,
	parseValue,
	type SettingKind,
} from "../shared/setting-value-text";
import { readWholeNumber } from "../shared/whole-number";
import type { Setting } from "./setting";

/** What a person enters, each kind uses only its own fields. */
export interface SettingDraft {
	readonly number: string;
	readonly days: string;
	readonly hours: string;
	readonly minutes: string;
	readonly seconds: string;
	readonly answer: string;
}

const emptyDraft: SettingDraft = {
	number: "",
	days: "",
	hours: "",
	minutes: "",
	seconds: "",
	answer: "",
};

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
			return createDurationDraft(parseValue(kind, text) ?? 0n);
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

function formatDuration(ticks: bigint): string {
	const { days, hours, minutes, seconds, fraction } = splitDuration(ticks);
	const time = [hours, minutes, seconds]
		.map((part) => part.toString().padStart(2, "0"))
		.join(":");
	return `${days > 0n ? `${days}.` : ""}${time}${fraction && `.${fraction}`}`;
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
		/^(.*?)(?:,(\d{1,7})|(?<=\d),)?$/.exec(seconds.trim()) ?? [];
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
