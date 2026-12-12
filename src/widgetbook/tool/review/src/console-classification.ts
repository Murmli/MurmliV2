import type { ErrorKind } from "./errors.ts";

const anotherExceptionPrefix = "Another exception was thrown: ";
const thrownMarker = /^The following .+ was thrown/;
const relevantWidgetMarker = "The relevant error-causing widget was";
const creationLocation = /(?:package:|file:\/\/\/)[^\s)]+\.dart:\d+:\d+/;
const numberPattern = /\d+(?:\.\d+)?/g;

export function classifyMessage(
	type: string,
	text: string,
): ErrorKind | undefined {
	if (type !== "error") {
		return undefined;
	}
	return text.includes("overflowed by") ? "overflow" : "exception";
}

export function normalizeSummary(text: string): string {
	const lines = (
		text.startsWith(anotherExceptionPrefix)
			? text.slice(anotherExceptionPrefix.length)
			: text
	).split(/\r?\n/);
	const thrownIndex = lines.findIndex((line) => thrownMarker.test(line));
	const summaryLine =
		lines.slice(thrownIndex + 1).find((line) => line.trim() !== "") ?? "";
	return summaryLine.replace(numberPattern, "#").trim();
}

export function extractSource(fullReport: string): string | undefined {
	const markerIndex = fullReport.indexOf(relevantWidgetMarker);
	if (markerIndex < 0) {
		return undefined;
	}
	return creationLocation.exec(fullReport.slice(markerIndex))?.[0];
}

export function isFullReport(text: string): boolean {
	return text.split(/\r?\n/).some((line) => thrownMarker.test(line));
}
