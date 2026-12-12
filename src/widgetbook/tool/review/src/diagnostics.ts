import type { Browser } from "playwright";
import { navigateTo, openCapturePage } from "./capture.ts";
import type { ErrorEvent } from "./errors.ts";
import type { CaptureTarget } from "./route.ts";

export async function rerunWithFullReport(
	browser: Browser,
	baseUrl: string,
	target: CaptureTarget,
): Promise<string[]> {
	const events: ErrorEvent[] = [];
	const capturePage = await openCapturePage(
		browser,
		baseUrl,
		target.device,
		events,
	);
	try {
		await navigateTo(capturePage, target);
		return events
			.filter(
				(event) => event.kind === "overflow" || event.kind === "exception",
			)
			.map((event) => event.text);
	} finally {
		await capturePage.page.context().close();
	}
}
