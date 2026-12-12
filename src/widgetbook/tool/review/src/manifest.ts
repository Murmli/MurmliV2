import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { platform, release } from "node:os";
import { join } from "node:path";
import type { Browser } from "playwright";
import type { CanaryReport } from "./canary.ts";
import type { CaptureProblem } from "./capture.ts";
import type { Device } from "./devices.ts";
import type { UseCase } from "./enumeration.ts";
import type { FlagKind } from "./flags.ts";
import { parseFlutterVersion } from "./flutter-version.ts";
import type { Selection } from "./groups.ts";
import type { Locations } from "./locations.ts";
import { runCommand } from "./process.ts";
import type { ReadbackEntry } from "./readback.ts";
import type { UnstableCapture } from "./stability.ts";

export type Environment = {
	flutter: string;
	dart: string;
	widgetbook: string;
	playwright: string;
	chromium: string;
	node: string;
	os: string;
};

export type DeviceDescription = Pick<
	Device,
	"label" | "width" | "height" | "deviceScaleFactor"
>;

export type Manifest = {
	schemaVersion: 1;
	runId: string;
	startedAt: string;
	finishedAt: string;
	durationSeconds: number;
	git: { sha: string; dirty: boolean };
	buildMode: "debug";
	versions: Environment;
	selection: Selection & {
		themes: readonly string[];
		languages: readonly string[];
		useCases: UseCase[];
	};
	canary: CanaryReport;
	devices: DeviceDescription[];
	readback: ReadbackEntry[];
	captureProblems: CaptureProblem[];
	unstable: UnstableCapture[];
	flags: Record<FlagKind, number>;
	errors: { groups: number; occurrences: number };
	workers: number;
	expected: number;
	captured: number;
	expectedCaptures: number;
	capturedCaptures: number;
	environmentFingerprint: string;
	valid: boolean;
	invalidReasons: string[];
};

export const unknownEnvironment: Environment = {
	flutter: "unknown",
	dart: "unknown",
	widgetbook: "unknown",
	playwright: "unknown",
	chromium: "unknown",
	node: "unknown",
	os: "unknown",
};

export function describeDevices(
	devices: readonly Device[],
): DeviceDescription[] {
	return devices.map(({ label, width, height, deviceScaleFactor }) => ({
		label,
		width,
		height,
		deviceScaleFactor,
	}));
}

export async function collectEnvironment(
	locations: Locations,
	browser: Browser,
): Promise<Environment> {
	const flutterVersion = parseFlutterVersion(
		await runCommand("fvm", ["flutter", "--version", "--machine"], {
			cwd: locations.widgetbookDirectory,
		}),
	);
	const playwrightPackage = JSON.parse(
		await readFile(
			join(locations.toolDirectory, "node_modules/playwright/package.json"),
			"utf8",
		),
	) as { version: string };
	return {
		flutter: flutterVersion.frameworkVersion,
		dart: flutterVersion.dartSdkVersion,
		widgetbook: await readWidgetbookVersion(locations.widgetbookDirectory),
		playwright: playwrightPackage.version,
		chromium: browser.version(),
		node: process.version,
		os: `${platform()} ${release()}`,
	};
}

export function environmentFingerprint(
	environment: Environment,
	devices: readonly DeviceDescription[],
): string {
	const canonical = JSON.stringify({
		versions: Object.entries(environment).sort(([left], [right]) =>
			left.localeCompare(right),
		),
		devices: devices.map(({ label, width, height, deviceScaleFactor }) => [
			label,
			width,
			height,
			deviceScaleFactor,
		]),
	});
	return createHash("sha256").update(canonical).digest("hex");
}

export function treeChangeReason(
	before: string,
	after: string,
): string | undefined {
	if (before === after) {
		return undefined;
	}
	return `the run changed the tracked tree\nbefore:\n${before}\nafter:\n${after}`;
}

export async function writeManifest(
	runFolder: string,
	manifest: Manifest,
): Promise<void> {
	await writeFile(
		join(runFolder, "manifest.json"),
		`${JSON.stringify(manifest, null, 2)}\n`,
	);
}

async function readWidgetbookVersion(
	widgetbookDirectory: string,
): Promise<string> {
	const lockfile = await readFile(
		join(widgetbookDirectory, "pubspec.lock"),
		"utf8",
	);
	const block = lockfile.match(/^ {2}widgetbook:\r?\n((?: {4}.*\r?\n)+)/m);
	const version = block?.[1].match(/^ {4}version: "([^"]+)"/m)?.[1];
	if (version === undefined) {
		throw new Error("pubspec.lock has no version of the widgetbook package.");
	}
	return version;
}
