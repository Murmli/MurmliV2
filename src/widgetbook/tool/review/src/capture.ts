import type { Browser, Page } from "playwright";
import type { Device } from "./devices.ts";
import { type CaptureTarget, routeFor } from "./route.ts";

const clockStart = Date.UTC(2026, 0, 1);
const startUpSettleMilliseconds = 1200;
const clockPauseOffsetMilliseconds = 20_000;
const captureSettleMilliseconds = 1000;

export async function openCapturePage(
	browser: Browser,
	baseUrl: string,
	device: Device,
): Promise<Page> {
	const context = await browser.newContext({
		viewport: { width: device.width, height: device.height },
		deviceScaleFactor: device.deviceScaleFactor,
		reducedMotion: "reduce",
		serviceWorkers: "block",
	});
	const page = await context.newPage();
	await page.clock.install({ time: clockStart });
	await page.goto(`${baseUrl}/`);
	await page.waitForSelector("flt-glass-pane", { state: "attached" });
	await page.waitForTimeout(startUpSettleMilliseconds);
	await page.clock.pauseAt(clockStart + clockPauseOffsetMilliseconds);
	return page;
}

export async function captureUseCase(
	page: Page,
	target: CaptureTarget,
): Promise<Buffer> {
	await page.evaluate((hash) => {
		location.hash = hash;
	}, routeFor(target));
	await page.clock.runFor(captureSettleMilliseconds);
	return page.screenshot();
}

export function captureFileName(target: CaptureTarget): string {
	const name = `${target.path.replaceAll("/", "__")}--${target.device.slug}--${target.theme}-${target.language}`;
	return `${name.replace(/[^A-Za-z0-9()_.-]/g, "-")}.png`;
}
