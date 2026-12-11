import { createHash } from "node:crypto";
import type { Browser, Page } from "playwright";
import type { Device } from "./devices.ts";
import { type CaptureTarget, groupValue, routeFor } from "./route.ts";

const clockStart = Date.UTC(2026, 0, 1);
const startUpSettleMilliseconds = 1200;
const clockPauseOffsetMilliseconds = 20_000;
const captureSettleMilliseconds = 1000;
const pngWidthOffset = 16;
const pngHeightOffset = 20;
const listedProblemFilesLimit = 20;

export type CaptureProblem = { file: string; problems: string[] };

export type CaptureCheckInput = {
	target: CaptureTarget;
	hash: string;
	documentLanguage: string;
	image: Buffer;
	welcomeHashes: ReadonlySet<string>;
};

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

export async function navigateTo(
	page: Page,
	target: CaptureTarget,
): Promise<void> {
	await page.evaluate((hash) => {
		location.hash = hash;
	}, routeFor(target));
	await page.clock.runFor(captureSettleMilliseconds);
}

export async function captureUseCase(
	page: Page,
	target: CaptureTarget,
	welcomeHashes: ReadonlySet<string>,
): Promise<{ image: Buffer; problems: string[] }> {
	await navigateTo(page, target);
	const observed = await page.evaluate(() => ({
		hash: location.hash,
		documentLanguage: document.documentElement.lang,
	}));
	const image = await page.screenshot();
	return {
		image,
		problems: checkCapture({ target, ...observed, image, welcomeHashes }),
	};
}

export function checkCapture(input: CaptureCheckInput): string[] {
	const { target, hash, documentLanguage, image, welcomeHashes } = input;
	const problems = queryProblems(target, hash);
	if (documentLanguage !== target.language) {
		problems.push(
			`document language is "${documentLanguage}", expected "${target.language}"`,
		);
	}
	const expectedWidth = target.device.width * target.device.deviceScaleFactor;
	const expectedHeight = target.device.height * target.device.deviceScaleFactor;
	const width = image.readUInt32BE(pngWidthOffset);
	const height = image.readUInt32BE(pngHeightOffset);
	if (width !== expectedWidth || height !== expectedHeight) {
		problems.push(
			`image is ${width}x${height} pixels, expected ${expectedWidth}x${expectedHeight}`,
		);
	}
	if (welcomeHashes.has(hashImage(image))) {
		problems.push("the image is the Widgetbook welcome page");
	}
	return problems;
}

export function captureProblemsReason(
	captureProblems: readonly CaptureProblem[],
): string | undefined {
	if (captureProblems.length === 0) {
		return undefined;
	}
	const listed = captureProblems
		.slice(0, listedProblemFilesLimit)
		.map(({ file, problems }) => `${file}: ${problems.join("; ")}`);
	const omitted = captureProblems.length - listed.length;
	if (omitted > 0) {
		listed.push(`and ${omitted} more`);
	}
	return `captures failed the state check: ${captureProblems.length}\n${listed.join("\n")}`;
}

export function hashImage(image: Buffer): string {
	return createHash("sha256").update(image).digest("hex");
}

export function captureFileName(target: CaptureTarget): string {
	const name = `${target.path.replaceAll("/", "__")}--${target.device.slug}--${target.theme}-${target.language}`;
	return `${name.replace(/[^A-Za-z0-9()_.-]/g, "-")}.png`;
}

function queryProblems(target: CaptureTarget, hash: string): string[] {
	const query = new URLSearchParams(hash.slice(hash.indexOf("?") + 1));
	const expectations: [string, string][] = [
		["path", target.path],
		["viewport", groupValue(target.device.label)],
		["theme", groupValue(target.theme)],
		["language", groupValue(target.language)],
	];
	return expectations.flatMap(([name, expected]) => {
		const actual = query.get(name);
		return actual === expected
			? []
			: [`address ${name} is "${actual}", expected "${expected}"`];
	});
}
