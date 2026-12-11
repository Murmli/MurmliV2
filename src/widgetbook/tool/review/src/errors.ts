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

export function isTargeted(event: ErrorEvent): event is TargetedErrorEvent {
	return event.target !== undefined;
}

export function occurrenceOf({ target }: TargetedErrorEvent): Occurrence {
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
