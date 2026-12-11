import type { Browser, Page } from "playwright";
import { canaryPaths } from "./canary.ts";
import { hashImage, navigateTo, openCapturePage } from "./capture.ts";
import { type Device, languages, themes } from "./devices.ts";

export type ProbeState = {
	width: number;
	height: number;
	devicePixelRatio: number;
	brightness: string;
	locale: string;
	disableAnimations: boolean;
};

export type ReadbackEntry = {
	device: string;
	theme: string;
	language: string;
	ok: boolean;
	mismatches: string[];
};

export type ProbePassResult = {
	readback: ReadbackEntry[];
	welcomeHashes: Map<string, Set<string>>;
};

const welcomePath = "review/unknown-path";
const number = "\\d+(?:\\.\\d+)?";

export function parseProbeText(lines: readonly string[]): ProbeState {
	const [width, height] = findValue(lines, "size", `${number}x${number}`)
		.split("x")
		.map(Number);
	return {
		width,
		height,
		devicePixelRatio: Number(findValue(lines, "dpr", number)),
		brightness: findValue(lines, "brightness", "\\w+"),
		locale: findValue(lines, "locale", "[\\w-]+"),
		disableAnimations:
			findValue(lines, "disableAnimations", "true|false") === "true",
	};
}

export function expectedProbeState(
	device: Device,
	theme: string,
	language: string,
): ProbeState {
	return {
		width: device.width,
		height: device.height,
		devicePixelRatio: device.addonPixelRatio,
		brightness: theme.toLowerCase(),
		locale: language,
		disableAnimations: true,
	};
}

export function probeMismatches(
	expected: ProbeState,
	actual: ProbeState,
): string[] {
	return (Object.keys(expected) as (keyof ProbeState)[])
		.filter((key) => expected[key] !== actual[key])
		.map((key) => `${key} expected ${expected[key]}, got ${actual[key]}`);
}

export function readbackReasons(entries: readonly ReadbackEntry[]): string[] {
	return entries
		.filter((entry) => !entry.ok)
		.map(
			({ device, theme, language, mismatches }) =>
				`state read-back failed: ${device}/${theme}/${language}: ${mismatches.join("; ")}`,
		);
}

export async function runProbePass(
	browser: Browser,
	baseUrl: string,
	devices: readonly Device[],
): Promise<ProbePassResult> {
	const readback: ReadbackEntry[] = [];
	const welcomeHashes = new Map<string, Set<string>>();
	for (const device of devices) {
		readback.push(...(await readDevice(browser, baseUrl, device)));
		welcomeHashes.set(
			device.slug,
			await collectWelcomeHashes(browser, baseUrl, device),
		);
	}
	return { readback, welcomeHashes };
}

async function readDevice(
	browser: Browser,
	baseUrl: string,
	device: Device,
): Promise<ReadbackEntry[]> {
	const page = await openCapturePage(browser, baseUrl, device);
	try {
		await page.locator("flt-semantics-placeholder").dispatchEvent("click");
		const entries: ReadbackEntry[] = [];
		for (const theme of themes) {
			for (const language of languages) {
				const mismatches = await readCombination(page, device, theme, language);
				entries.push({
					device: device.label,
					theme,
					language,
					ok: mismatches.length === 0,
					mismatches,
				});
			}
		}
		return entries;
	} finally {
		await page.context().close();
	}
}

async function readCombination(
	page: Page,
	device: Device,
	theme: string,
	language: string,
): Promise<string[]> {
	try {
		await navigateTo(page, {
			path: canaryPaths.probe,
			device,
			theme,
			language,
		});
		const lines = await page.evaluate(() =>
			[...document.querySelectorAll("flt-semantics")].map(
				(element) => element.textContent ?? "",
			),
		);
		return probeMismatches(
			expectedProbeState(device, theme, language),
			parseProbeText(lines),
		);
	} catch (error) {
		return [error instanceof Error ? error.message : String(error)];
	}
}

async function collectWelcomeHashes(
	browser: Browser,
	baseUrl: string,
	device: Device,
): Promise<Set<string>> {
	const page = await openCapturePage(browser, baseUrl, device);
	try {
		const hashes = new Set<string>();
		for (const theme of themes) {
			for (const language of languages) {
				await navigateTo(page, { path: welcomePath, device, theme, language });
				hashes.add(hashImage(await page.screenshot()));
			}
		}
		return hashes;
	} finally {
		await page.context().close();
	}
}

function findValue(
	lines: readonly string[],
	key: string,
	valuePattern: string,
): string {
	const pattern = new RegExp(`^${key}=(${valuePattern})$`);
	for (const line of lines) {
		const value = pattern.exec(line)?.[1];
		if (value !== undefined) {
			return value;
		}
	}
	throw new Error(`the probe shows no ${key} line`);
}
