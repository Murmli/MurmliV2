import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { chromium } from "playwright";
import { parseArguments, usage } from "./arguments.ts";
import { buildWidgetbook } from "./build.ts";
import { captureFileName, captureUseCase, openCapturePage } from "./capture.ts";
import { type Device, languages, themes } from "./devices.ts";
import {
	countGeneratedUseCases,
	parseUseCases,
	type UseCase,
} from "./enumeration.ts";
import { readHead, readStatus } from "./git.ts";
import { selectUseCases, unassignedPaths } from "./groups.ts";
import { captureJobs } from "./jobs.ts";
import { resolveLocations } from "./locations.ts";
import {
	collectEnvironment,
	describeDevices,
	environmentFingerprint,
	type Manifest,
	treeChangeReason,
	writeManifest,
} from "./manifest.ts";
import { checkPrerequisites } from "./preflight.ts";
import type { CaptureTarget } from "./route.ts";
import { createRunFolder, runFolderName } from "./run-folder.ts";
import { startServer } from "./server.ts";
import { runWorkers } from "./workers.ts";

const parsed = parseArguments(process.argv.slice(2));
if ("error" in parsed) {
	console.error(`${parsed.error}\n${usage}`);
	process.exit(2);
}

const locations = resolveLocations();
const missingPrerequisites = await checkPrerequisites(locations);
if (missingPrerequisites.length > 0) {
	console.error(missingPrerequisites.join("\n"));
	process.exit(2);
}

const startedAt = new Date();
const sha = await readHead(locations.repositoryRoot);
const statusBefore = await readStatus(locations.repositoryRoot);
const runId = runFolderName(startedAt, sha);
const runFolder = await createRunFolder(locations.reviewOutputDirectory, runId);
const useCasesFile = join(runFolder, "use-cases.json");

const invalidReasons: string[] = [];
let usageFailure = false;
let selected: UseCase[] = [];
let targets: CaptureTarget[] = [];
const writtenCaptures = new Map<string, number>();

const browser = await chromium.launch();
try {
	await buildWidgetbook(locations, useCasesFile);
	const useCases = parseUseCases(await readFile(useCasesFile, "utf8"));
	const generatedCount = countGeneratedUseCases(
		await readFile(locations.generatedDirectoriesFile, "utf8"),
	);
	const unassigned = unassignedPaths(useCases);
	if (unassigned.length > 0) {
		invalidReasons.push(`use cases without group: ${unassigned.join(", ")}`);
	}
	if (generatedCount !== useCases.length) {
		invalidReasons.push(
			`enumeration incomplete: ${generatedCount} generated, ${useCases.length} enumerated`,
		);
	}
	selected = selectUseCases(useCases, parsed.selection);
	if (invalidReasons.length === 0) {
		if (selected.length === 0) {
			usageFailure = true;
			invalidReasons.push(
				`No use case matches the selection ${JSON.stringify(parsed.selection)}.`,
			);
		} else {
			targets = captureJobs(selected);
			await capture(parsed.workers);
			if (
				capturedUseCases() !== selected.length ||
				capturedCaptures() !== targets.length
			) {
				invalidReasons.push(
					`capture incomplete: ${describeCounts()} (expected ${selected.length} use cases, ${targets.length} captures)`,
				);
			}
		}
	}
} catch (error) {
	invalidReasons.push(error instanceof Error ? error.message : String(error));
} finally {
	const treeChange = treeChangeReason(
		statusBefore,
		await readStatus(locations.repositoryRoot),
	);
	if (treeChange !== undefined) {
		invalidReasons.push(treeChange);
	}
	const finishedAt = new Date();
	const versions = await collectEnvironment(locations, browser);
	await browser.close();
	const deviceDescriptions = describeDevices(devicesOf(targets));
	const manifest: Manifest = {
		schemaVersion: 1,
		runId,
		startedAt: startedAt.toISOString(),
		finishedAt: finishedAt.toISOString(),
		durationSeconds: Math.round(
			(finishedAt.getTime() - startedAt.getTime()) / 1000,
		),
		git: { sha, dirty: statusBefore !== "" },
		buildMode: "debug",
		versions,
		selection: {
			...parsed.selection,
			themes,
			languages,
			useCases: selected,
		},
		devices: deviceDescriptions,
		workers: parsed.workers,
		expected: selected.length,
		captured: capturedUseCases(),
		expectedCaptures: targets.length,
		capturedCaptures: capturedCaptures(),
		environmentFingerprint: environmentFingerprint(
			versions,
			deviceDescriptions,
		),
		valid: invalidReasons.length === 0,
		invalidReasons,
	};
	await writeManifest(runFolder, manifest);
	if (selected.length > 0) {
		console.log(`${describeCounts()} in ${runFolder}`);
	}
	if (!manifest.valid) {
		console.error(invalidReasons.join("\n"));
		process.exitCode = usageFailure ? 2 : 1;
	}
}

async function capture(workerCount: number): Promise<void> {
	const server = await startServer(locations.webBuildDirectory);
	try {
		for (const device of devicesOf(targets)) {
			await runWorkers(
				targets.filter((target) => target.device === device),
				workerCount,
				async () => {
					const page = await openCapturePage(browser, server.url, device);
					return {
						async work(target: CaptureTarget) {
							await writeFile(
								join(runFolder, "captures", captureFileName(target)),
								await captureUseCase(page, target),
							);
							writtenCaptures.set(
								target.path,
								(writtenCaptures.get(target.path) ?? 0) + 1,
							);
						},
						close: () => page.context().close(),
					};
				},
			);
		}
	} finally {
		await server.close();
	}
}

function devicesOf(captureTargets: readonly CaptureTarget[]): Device[] {
	return [...new Set(captureTargets.map((target) => target.device))];
}

function capturedUseCases(): number {
	return selected.filter(
		(useCase) =>
			writtenCaptures.get(useCase.path) ===
			targets.filter((target) => target.path === useCase.path).length,
	).length;
}

function capturedCaptures(): number {
	return [...writtenCaptures.values()].reduce((sum, count) => sum + count, 0);
}

function describeCounts(): string {
	return `captured ${capturedUseCases()} of ${selected.length} use cases, ${capturedCaptures()} of ${targets.length} captures`;
}
