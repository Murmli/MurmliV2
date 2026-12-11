import type { Browser } from "playwright";
import { navigateTo, openCapturePage } from "./capture.ts";
import type { ErrorEvent, TargetedErrorEvent } from "./errors.ts";
import type { CaptureTarget } from "./route.ts";

export async function rerunWithFullReport(
	browser: Browser,
	baseUrl: string,
	target: CaptureTarget,
): Promise<string | undefined> {
	const events: ErrorEvent[] = [];
	const capturePage = await openCapturePage(
		browser,
		baseUrl,
		target.device,
		events,
	);
	try {
		await navigateTo(capturePage, target);
		return events.find(
			(event) => event.kind === "overflow" || event.kind === "exception",
		)?.text;
	} finally {
		await capturePage.page.context().close();
	}
}

export async function collectFullReports(
	browser: Browser,
	baseUrl: string,
	events: readonly TargetedErrorEvent[],
): Promise<Map<string, string>> {
	const firstTargets = new Map<string, CaptureTarget>();
	for (const { target } of events) {
		if (!firstTargets.has(target.path)) {
			firstTargets.set(target.path, target);
		}
	}
	const reports = new Map<string, string>();
	for (const [path, target] of firstTargets) {
		const report = await rerunWithFullReport(browser, baseUrl, target);
		if (report !== undefined) {
			reports.set(path, report);
		}
	}
	return reports;
}
