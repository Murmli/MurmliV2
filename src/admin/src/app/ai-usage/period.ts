/** First and last day as yyyy-MM-dd, both included. */
export interface Period {
	readonly from: string;
	readonly to: string;
}

const maximumDayCount = 366;
const millisecondsPerDay = 24 * 60 * 60 * 1000;

/** The limits of the API. False also for text that is no calendar day. */
export function isPeriodAllowed({ from, to }: Period): boolean {
	const first = parseDay(from);
	const last = parseDay(to);
	return (
		first !== null &&
		last !== null &&
		last >= first &&
		last - first < maximumDayCount * millisecondsPerDay
	);
}

export function createPeriod(lastDay: string, dayCount: number): Period {
	const from = Date.parse(lastDay) - (dayCount - 1) * millisecondsPerDay;
	return { from: formatDay(from), to: lastDay };
}

function parseDay(text: string): number | null {
	const time = Date.parse(text);
	// Browsers also parse other formats, and some move February 30 to March
	return !Number.isNaN(time) && formatDay(time) === text ? time : null;
}

function formatDay(time: number): string {
	return new Date(time).toISOString().slice(0, 10);
}
