import type { Browser } from "playwright";
import { canaryPaths } from "./canary.ts";
import { type CapturePage, navigateTo, openCapturePage } from "./capture.ts";
import { hashImage } from "./capture-check.ts";
import { type Device, languages, themes } from "./devices.ts";
import type { ErrorEvent } from "./errors.ts";
import {
	expectedProbeState,
	parseProbeText,
	probeMismatches,
} from "./probe-state.ts";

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
	startupEvents: ErrorEvent[];
};

const welcomePath = "review/unknown-path";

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
	const events: ErrorEvent[] = [];
	for (const device of devices) {
		readback.push(...(await readDevice(browser, baseUrl, device, events)));
		welcomeHashes.set(
			device.slug,
			await collectWelcomeHashes(browser, baseUrl, device, events),
		);
	}
	return {
		readback,
		welcomeHashes,
		startupEvents: events.filter((event) => event.target === undefined),
	};
}

async function readDevice(
	browser: Browser,
	baseUrl: string,
	device: Device,
	events: ErrorEvent[],
): Promise<ReadbackEntry[]> {
	const capturePage = await openCapturePage(browser, baseUrl, device, events);
	const { page } = capturePage;
	try {
		await page.locator("flt-semantics-placeholder").dispatchEvent("click");
		const entries: ReadbackEntry[] = [];
		for (const theme of themes) {
			for (const language of languages) {
				const mismatches = await readCombination(
					capturePage,
					device,
					theme,
					language,
				);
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
	capturePage: CapturePage,
	device: Device,
	theme: string,
	language: string,
): Promise<string[]> {
	try {
		await navigateTo(capturePage, {
			path: canaryPaths.probe,
			device,
			theme,
			language,
		});
		const lines = await capturePage.page.evaluate(() =>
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
	events: ErrorEvent[],
): Promise<Set<string>> {
	const capturePage = await openCapturePage(browser, baseUrl, device, events);
	const { page } = capturePage;
	try {
		const hashes = new Set<string>();
		for (const theme of themes) {
			for (const language of languages) {
				await navigateTo(capturePage, {
					path: welcomePath,
					device,
					theme,
					language,
				});
				hashes.add(hashImage(await page.screenshot()));
			}
		}
		return hashes;
	} finally {
		await page.context().close();
	}
}
