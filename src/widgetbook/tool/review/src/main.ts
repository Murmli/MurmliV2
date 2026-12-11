import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { type Browser, chromium } from "playwright";
import { parseArguments, usage } from "./arguments.ts";
import { buildWidgetbook, runBuildRunner } from "./build.ts";
import {
	type CanaryReport,
	canaryPaths,
	canaryResidue,
	partitionUseCases,
	removeCanary,
} from "./canary.ts";
import {
	type CaptureProblem,
	captureFileName,
	captureProblemsReason,
	captureUseCase,
	openCapturePage,
} from "./capture.ts";
import { type Device, languages, themes } from "./devices.ts";
import { parseUseCases, type UseCase } from "./enumeration.ts";
import { readHead, readStatus } from "./git.ts";
import { selectUseCases, unassignedPaths } from "./groups.ts";
import { captureJobs } from "./jobs.ts";
import { resolveLocations } from "./locations.ts";
import { acquireLock } from "./lock.ts";
import {
	collectEnvironment,
	describeDevices,
	environmentFingerprint,
	type Manifest,
	treeChangeReason,
	writeManifest,
} from "./manifest.ts";
import { checkPrerequisites } from "./preflight.ts";
import {
	type ReadbackEntry,
	readbackReasons,
	runProbePass,
} from "./readback.ts";
import type { CaptureTarget } from "./route.ts";
import { createRunFolder, runFolderName } from "./run-folder.ts";
import { startServer } from "./server.ts";
import { runWorkers } from "./workers.ts";

const argumentsResult = parseArguments(process.argv.slice(2));
if ("error" in argumentsResult) {
	console.error(`${argumentsResult.error}\n${usage}`);
	process.exit(2);
}
const parsed = argumentsResult;

const locations = resolveLocations();
const missingPrerequisites = await checkPrerequisites(locations);
if (missingPrerequisites.length > 0) {
	console.error(missingPrerequisites.join("\n"));
	process.exit(2);
}

const lock = await acquireLock(locations.lockFile, new Date()).catch(
	(error: unknown) => {
		console.error(error instanceof Error ? error.message : String(error));
		return process.exit(1);
	},
);

const cleanups: (() => Promise<void>)[] = [onceOnly(() => lock.release())];
let cleanupRun: Promise<void> | undefined;
let signalReceived = false;
process.on("SIGINT", handleSignal);
process.on("SIGTERM", handleSignal);

const invalidReasons: string[] = [];
let usageFailure = false;
let selected: UseCase[] = [];
let targets: CaptureTarget[] = [];
const writtenCaptures = new Map<string, number>();
const captureProblems: CaptureProblem[] = [];
let readback: ReadbackEntry[] = [];

try {
	await review();
} finally {
	await runCleanups();
}

async function review(): Promise<void> {
	const startedAt = new Date();
	const sha = await readHead(locations.repositoryRoot);
	const statusBefore = await readStatus(locations.repositoryRoot);
	const runId = runFolderName(startedAt, sha);
	const runFolder = await createRunFolder(
		locations.reviewOutputDirectory,
		runId,
	);
	const useCasesFile = join(runFolder, "use-cases.json");
	const canary: CanaryReport = {
		installed: false,
		removed: false,
		pathsInBuild: [],
	};

	const browser = await chromium.launch();
	cleanups.push(onceOnly(() => browser.close()));
	try {
		cleanups.push(onceOnly(removeAndRegenerateCanary));
		if (await removeCanary(locations)) {
			console.log("removed a canary left by an interrupted run");
			await runBuildRunner(locations);
		}
		const generatedCount = await buildWidgetbook(
			locations,
			useCasesFile,
			canary,
		);
		const useCases = parseUseCases(await readFile(useCasesFile, "utf8"));
		const partition = partitionUseCases(useCases);
		canary.pathsInBuild = partition.canary.map((useCase) => useCase.path);
		if (
			Object.values(canaryPaths).some(
				(path) => !canary.pathsInBuild.includes(path),
			)
		) {
			invalidReasons.push("canary use cases missing from the build");
		}
		const unassigned = unassignedPaths(useCases);
		if (unassigned.length > 0) {
			invalidReasons.push(`use cases without group: ${unassigned.join(", ")}`);
		}
		if (generatedCount !== useCases.length) {
			invalidReasons.push(
				`enumeration incomplete: ${generatedCount} generated, ${useCases.length} enumerated`,
			);
		}
		selected = selectUseCases(partition.real, parsed.selection);
		if (invalidReasons.length === 0) {
			if (selected.length === 0) {
				usageFailure = true;
				invalidReasons.push(
					`No use case matches the selection ${JSON.stringify(parsed.selection)}.`,
				);
			} else {
				targets = captureJobs(selected);
				const proceeded = await capture(browser, runFolder, parsed.workers);
				if (
					proceeded &&
					(capturedUseCases() !== selected.length ||
						capturedCaptures() !== targets.length)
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
		const problemsReason = captureProblemsReason(captureProblems);
		if (problemsReason !== undefined) {
			invalidReasons.push(problemsReason);
		}
		const residue = await canaryResidue(locations);
		if (residue !== undefined) {
			invalidReasons.push(residue);
		}
		const treeChange = treeChangeReason(
			statusBefore,
			await readStatus(locations.repositoryRoot),
		);
		if (treeChange !== undefined) {
			invalidReasons.push(treeChange);
		}
		const finishedAt = new Date();
		const versions = await collectEnvironment(locations, browser);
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
			canary,
			devices: deviceDescriptions,
			readback,
			captureProblems,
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
}

async function capture(
	browser: Browser,
	runFolder: string,
	workerCount: number,
): Promise<boolean> {
	const server = await startServer(locations.webBuildDirectory);
	const closeServer = onceOnly(() => server.close());
	cleanups.push(closeServer);
	try {
		const devices = devicesOf(targets);
		const probePass = await runProbePass(browser, server.url, devices);
		readback = probePass.readback;
		const readbackFailures = readbackReasons(readback);
		invalidReasons.push(...readbackFailures);
		if (readbackFailures.length > 0) {
			return false;
		}
		for (const device of devices) {
			const welcomeHashes = probePass.welcomeHashes.get(device.slug);
			if (welcomeHashes === undefined) {
				throw new Error(`no welcome page reference for ${device.label}`);
			}
			await runWorkers(
				targets.filter((target) => target.device === device),
				workerCount,
				async () => {
					const page = await openCapturePage(browser, server.url, device);
					return {
						async work(target: CaptureTarget) {
							const { image, problems } = await captureUseCase(
								page,
								target,
								welcomeHashes,
							);
							const file = captureFileName(target);
							await writeFile(join(runFolder, "captures", file), image);
							if (problems.length > 0) {
								captureProblems.push({ file, problems });
							}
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
		return true;
	} finally {
		await closeServer();
	}
}

async function removeAndRegenerateCanary(): Promise<void> {
	if (await removeCanary(locations)) {
		await runBuildRunner(locations);
	}
}

function onceOnly(action: () => Promise<unknown>): () => Promise<void> {
	let started: Promise<unknown> | undefined;
	return async () => {
		started ??= action();
		await started;
	};
}

function runCleanups(): Promise<void> {
	cleanupRun ??= (async () => {
		for (const cleanup of cleanups.toReversed()) {
			try {
				await cleanup();
			} catch (error) {
				console.error(
					`cleanup failed: ${error instanceof Error ? error.message : String(error)}`,
				);
			}
		}
	})();
	return cleanupRun;
}

function handleSignal(): void {
	if (signalReceived) {
		process.exit(130);
	}
	signalReceived = true;
	void runCleanups().finally(() => process.exit(130));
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
