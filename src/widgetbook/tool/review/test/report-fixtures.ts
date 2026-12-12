import { languages, phoneDevices, themes } from "../src/devices.ts";
import type { Evidence, Finding } from "../src/findings.ts";
import type { Manifest } from "../src/manifest.ts";
import type { ReportData } from "../src/report.ts";
import { captureFileName } from "../src/route.ts";

export const runFolderName = "2026-12-11T19-30-05Z-ab12cd3";

export const useCasePath = "foundations/tokens/apptypography/text-styles";

export function manifestFixture(overrides: Partial<Manifest> = {}): Manifest {
	return {
		schemaVersion: 1,
		runId: runFolderName,
		startedAt: "2026-12-11T19:30:05.000Z",
		finishedAt: "2026-12-11T19:34:05.000Z",
		durationSeconds: 240,
		git: { sha: "ab12cd3ef4567890ab12cd3ef4567890ab12cd3e", dirty: false },
		buildMode: "debug",
		versions: {
			flutter: "3.50.2",
			dart: "3.14.2",
			widgetbook: "3.25.0",
			playwright: "1.66.0",
			chromium: "150.0.0.0",
			node: "v26.0.0",
			os: "win32 10.0.26300",
		},
		selection: {
			group: "foundations",
			themes,
			languages,
			useCases: [{ path: useCasePath, name: "Text styles" }],
		},
		canary: {
			installed: true,
			removed: true,
			pathsInBuild: [],
			detected: { overflow: true, exception: true, async: true },
		},
		devices: phoneDevices.map(
			({ label, width, height, deviceScaleFactor }) => ({
				label,
				width,
				height,
				deviceScaleFactor,
			}),
		),
		readback: [],
		captureProblems: [],
		unstable: [],
		flags: {
			empty: 0,
			monochrome: 0,
			edge: 0,
			"identical-theme": 0,
			"identical-language": 0,
		},
		errors: { groups: 0, occurrences: 0 },
		workers: 3,
		expected: 1,
		captured: 1,
		expectedCaptures: 4,
		capturedCaptures: 4,
		environmentFingerprint: "0".repeat(64),
		valid: true,
		invalidReasons: [],
		...overrides,
	};
}

export function capturesFor(
	paths: readonly string[],
	deviceIndexes: readonly number[],
): ReportData["captures"] {
	return paths.flatMap((path) =>
		deviceIndexes.flatMap((deviceIndex) =>
			themes.flatMap((theme) =>
				languages.map((language) => {
					const target = {
						path,
						device: phoneDevices[deviceIndex],
						theme,
						language,
					};
					return {
						target,
						file: captureFileName(target),
						unstable: false,
						flags: [],
					};
				}),
			),
		),
	);
}

export function evidenceFor(overrides: Partial<Evidence> = {}): Evidence {
	return {
		useCase: useCasePath,
		device: "iPhone 13",
		theme: "Light",
		language: "de",
		screenshot: captureFileName({
			path: useCasePath,
			device: phoneDevices[0],
			theme: "Light",
			language: "de",
		}),
		run: runFolderName,
		...overrides,
	};
}

export function findingFor(overrides: Partial<Finding> = {}): Finding {
	return {
		origin: "agent",
		category: "design-basis",
		severity: "should",
		title: "Radius weicht vom Board ab",
		standard: { source: "Board Design-Basis", reference: "Radien" },
		evidence: [evidenceFor()],
		recommendation: "Radius auf 16 setzen",
		...overrides,
	};
}
