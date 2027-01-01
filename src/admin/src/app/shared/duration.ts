// The resolution of .NET, so no fraction of a second gets lost
export const ticksPerSecond = 10_000_000n;
export const ticksPerMinute = 60n * ticksPerSecond;
export const ticksPerHour = 60n * ticksPerMinute;
export const ticksPerDay = 24n * ticksPerHour;
const fractionDigits = 7;

const listFormat = new Intl.ListFormat("de-DE");
const dayFormat = createUnitFormat("day");
const hourFormat = createUnitFormat("hour");
const minuteFormat = createUnitFormat("minute");
const secondFormat = createUnitFormat("second");

export function describeSeconds(seconds: number): string {
	return describeDuration(BigInt(seconds) * ticksPerSecond);
}

export function describeDuration(ticks: bigint): string {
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

export function splitDuration(ticks: bigint) {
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

export function parseDuration(text: string): bigint | null {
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

export function parseFraction(digits: string): bigint {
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
