import { setTimeout as sleep } from "node:timers/promises";
import type { Page, Request } from "playwright";

export type UnstableReason = "changing" | "pending-requests";

export type UnstableCapture = { file: string; reason: UnstableReason };

export type CaptureSteps = {
	runFor(milliseconds: number): Promise<void>;
	screenshot(): Promise<Buffer>;
};

export type RequestTracker = { inFlight(): number };

const idlePollMilliseconds = 50;

export async function captureStable(
	steps: CaptureSteps,
): Promise<{ image: Buffer; stable: boolean }> {
	const first = await shootAfterAdvance(steps);
	if (first.equal) {
		return { image: first.image, stable: true };
	}
	await steps.runFor(2000);
	const second = await shootAfterAdvance(steps);
	return { image: second.image, stable: second.equal };
}

export function trackRequests(page: Page): RequestTracker {
	const pending = new Set<Request>();
	page.on("request", (request) => pending.add(request));
	page.on("requestfinished", (request) => pending.delete(request));
	page.on("requestfailed", (request) => pending.delete(request));
	return { inFlight: () => pending.size };
}

export async function waitForIdle(
	tracker: RequestTracker,
	timeoutMilliseconds: number,
): Promise<boolean> {
	const deadline = Date.now() + timeoutMilliseconds;
	while (tracker.inFlight() > 0) {
		if (Date.now() >= deadline) {
			return false;
		}
		await sleep(idlePollMilliseconds);
	}
	return true;
}

async function shootAfterAdvance(
	steps: CaptureSteps,
): Promise<{ image: Buffer; equal: boolean }> {
	const before = await steps.screenshot();
	await steps.runFor(100);
	const after = await steps.screenshot();
	return { image: after, equal: before.equals(after) };
}
