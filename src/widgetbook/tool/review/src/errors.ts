import type { BrowserContext, Page } from "playwright";
import { type CaptureTarget, captureFileName } from "./route.ts";

export type ErrorKind =
	| "overflow"
	| "exception"
	| "page-error"
	| "request-failed";

export type ErrorEvent = {
	kind: ErrorKind;
	text: string;
	target: CaptureTarget | undefined;
};

export type TargetedErrorEvent = ErrorEvent & { target: CaptureTarget };

export type Occurrence = {
	useCase: string;
	device: string;
	theme: string;
	language: string;
	capture: string;
};

export type ErrorGroup = {
	fingerprint: string;
	kind: ErrorKind;
	summary: string;
	source?: string;
	detail?: string;
	occurrences: Occurrence[];
};

const anotherExceptionPrefix = "Another exception was thrown: ";
const thrownMarker = /^The following .+ was thrown/;
const relevantWidgetMarker = "The relevant error-causing widget was";
const creationLocation = /(?:package:|file:\/\/\/)[^\s)]+\.dart:\d+:\d+/;
const numberPattern = /\d+(?:\.\d+)?/g;
const allowedHostname = "127.0.0.1";
const failedStatusThreshold = 400;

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

export function errorKey({ kind, text }: ErrorEvent): string {
	return `${kind}|${normalizeSummary(text)}`;
}

export function groupErrors(
	events: readonly TargetedErrorEvent[],
	details: ReadonlyMap<string, readonly string[]>,
): ErrorGroup[] {
	const groups = new Map<string, ErrorGroup>();
	for (const event of events) {
		const summary = normalizeSummary(event.text);
		const key = errorKey(event);
		const matchingDetail = details
			.get(key)
			?.find(
				(text) => isFullReport(text) && normalizeSummary(text) === summary,
			);
		const source =
			matchingDetail === undefined ? undefined : extractSource(matchingDetail);
		const fingerprint = source === undefined ? key : `${key}|${source}`;
		const group = groups.get(fingerprint) ?? {
			fingerprint,
			kind: event.kind,
			summary,
			...(source === undefined ? {} : { source }),
			...(matchingDetail === undefined ? {} : { detail: matchingDetail }),
			occurrences: [],
		};
		const occurrence = occurrenceOf(event);
		if (
			!group.occurrences.some((known) => known.capture === occurrence.capture)
		) {
			group.occurrences.push(occurrence);
		}
		groups.set(fingerprint, group);
	}
	return [...groups.values()]
		.map((group) => ({
			...group,
			occurrences: group.occurrences.toSorted((left, right) =>
				left.capture.localeCompare(right.capture),
			),
		}))
		.sort(
			(left, right) =>
				left.kind.localeCompare(right.kind) ||
				left.summary.localeCompare(right.summary) ||
				left.fingerprint.localeCompare(right.fingerprint),
		);
}

export function isTargeted(event: ErrorEvent): event is TargetedErrorEvent {
	return event.target !== undefined;
}

function isFullReport(text: string): boolean {
	return text.split(/\r?\n/).some((line) => thrownMarker.test(line));
}

function occurrenceOf({ target }: TargetedErrorEvent): Occurrence {
	return {
		useCase: target.path,
		device: target.device.label,
		theme: target.theme,
		language: target.language,
		capture: captureFileName(target),
	};
}

export async function attachErrorCollector(
	page: Page,
	context: BrowserContext,
	currentTarget: () => CaptureTarget | undefined,
	events: ErrorEvent[],
): Promise<void> {
	const record = (kind: ErrorKind, text: string): void => {
		events.push({ kind, text, target: currentTarget() });
	};
	await context.route(
		(url) => url.hostname !== allowedHostname,
		(route) => route.abort(),
	);
	page.on("console", (message) => {
		const kind = classifyMessage(message.type(), message.text());
		if (kind !== undefined) {
			record(kind, message.text());
		}
	});
	page.on("pageerror", (error) => record("page-error", String(error)));
	page.on("requestfailed", (request) =>
		record(
			"request-failed",
			`${request.url()} ${request.failure()?.errorText ?? ""}`.trim(),
		),
	);
	page.on("response", (response) => {
		if (response.status() >= failedStatusThreshold) {
			record("request-failed", `${response.status()} ${response.url()}`);
		}
	});
}
