import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { type Browser, chromium } from "playwright";
import { parseArguments, usage } from "./arguments.ts";
import { deriveAutoFindings, singleGroupOf } from "./auto-findings.ts";
import { buildWidgetbook, runBuildRunner } from "./build.ts";
import {
	assessCanary,
	type CanaryEvents,
	type CanaryReport,
	canaryNames,
	canaryPaths,
	canaryResidue,
	isCanaryPath,
	partitionUseCases,
	removeCanary,
	runCanaryPass,
} from "./canary.ts";
import {
	type CaptureProblem,
	captureProblemsReason,
	captureUseCase,
	openCapturePage,
} from "./capture.ts";
import { hashImage } from "./capture-check.ts";
import { type Device, languages, themes } from "./devices.ts";
import { rerunWithFullReport } from "./diagnostics.ts";
import { parseUseCases, type UseCase } from "./enumeration.ts";
import {
	type ErrorEvent,
	errorKey,
	groupErrors,
	isTargeted,
	type TargetedErrorEvent,
} from "./errors.ts";
import {
	captureFlags,
	countFlags,
	type Flag,
	flagThresholds,
	type HashedCapture,
	pairFlags,
} from "./flags.ts";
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
	unknownEnvironment,
	writeManifest,
} from "./manifest.ts";
import { checkPrerequisites } from "./preflight.ts";
import { terminateChildren } from "./process.ts";
import {
	type ReadbackEntry,
	readbackReasons,
	runProbePass,
} from "./readback.ts";
import { renderReport } from "./report.ts";
import { runReportCommand } from "./report-command.ts";
import { readReportData } from "./report-data.ts";
import { type CaptureTarget, captureFileName } from "./route.ts";
import { createRunFolder, runFolderName } from "./run-folder.ts";
import { startServer } from "./server.ts";
import type { UnstableCapture } from "./stability.ts";
import { runWorkers } from "./workers.ts";

const argumentsResult = parseArguments(process.argv.slice(2));
if ("error" in argumentsResult) {
	console.error(`${argumentsResult.error}\n${usage}`);
	process.exit(2);
}
if (argumentsResult.command === "report") {
	process.exit(await runReportCommand(argumentsResult));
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

const restoreCanary = onceOnly(async () => {
	const removed = await removeCanary(locations);
	if (removed) {
		await runBuildRunner(locations);
	}
	return removed;
});
const cleanups: (() => Promise<unknown>)[] = [onceOnly(() => lock.release())];
const interruption = new AbortController();
for (const signal of ["SIGINT", "SIGTERM", "SIGHUP", "SIGBREAK"] as const) {
	process.on(signal, handleSignal);
}

const invalidReasons: string[] = [];
let usageFailure = false;
let selected: UseCase[] = [];
let targets: CaptureTarget[] = [];
const writtenCaptures = new Map<string, number>();
const captureProblems: CaptureProblem[] = [];
let readback: ReadbackEntry[] = [];
const unstableCaptures: UnstableCapture[] = [];
const hashedCaptures: HashedCapture[] = [];
const captureFlagList: Flag[] = [];
const events: ErrorEvent[] = [];
let canaryEvents: CanaryEvents | undefined;
const fullReports = new Map<string, string[]>();

try {
	await review();
} finally {
	await runCleanups();
}
if (interruption.signal.aborted) {
	process.exit(130);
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
		detected: { overflow: false, exception: false, async: false },
	};

	// Playwright's SIGINT handler exits the process once the browser is closed and cuts the cleanup of this tool short
	const browser = await chromium.launch({
		handleSIGINT: false,
		handleSIGTERM: false,
		handleSIGHUP: false,
	});
	const closeBrowser = onceOnly(() => browser.close());
	cleanups.push(closeBrowser);
	interruption.signal.addEventListener(
		"abort",
		() => {
			closeBrowser().catch(() => undefined);
		},
		{ once: true },
	);
	try {
		cleanups.push(restoreCanary);
		let generatedCount: number;
		try {
			generatedCount = await buildWidgetbook(
				locations,
				useCasesFile,
				canary,
				interruption.signal,
			);
		} finally {
			canary.removed = await restoreCanary();
		}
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
		if (!interruption.signal.aborted) {
			invalidReasons.push(errorMessage(error));
		}
	} finally {
		const problemsReason = captureProblemsReason(captureProblems);
		if (problemsReason !== undefined) {
			invalidReasons.push(problemsReason);
		}
		if (canaryEvents !== undefined) {
			canary.detected = assessCanary(canaryEvents);
			for (const name of canaryNames) {
				if (!canary.detected[name]) {
					invalidReasons.push(`canary not detected: ${name}`);
				}
			}
		}
		const startupEvents = events.filter((event) => event.target === undefined);
		if (startupEvents.length > 0) {
			invalidReasons.push(
				`errors during page start-up: ${startupEvents.length}`,
			);
		}
		const groups = groupErrors(realEvents(), fullReports);
		await writeFile(
			join(runFolder, "errors.json"),
			`${JSON.stringify({ startup: startupEvents, canary: canaryEvents ?? null, groups }, null, 2)}\n`,
		);
		const flags = [...captureFlagList, ...pairFlags(hashedCaptures)].toSorted(
			(left, right) =>
				left.kind.localeCompare(right.kind) ||
				left.files[0].localeCompare(right.files[0]),
		);
		await writeFile(
			join(runFolder, "flags.json"),
			`${JSON.stringify({ thresholds: flagThresholds, flags }, null, 2)}\n`,
		);
		const autoFindings = deriveAutoFindings(groups, flags, runId);
		await writeFile(
			join(runFolder, "auto-findings.json"),
			`${JSON.stringify({ run: runId, group: singleGroupOf(selected.map((useCase) => useCase.path)), findings: autoFindings }, null, 2)}\n`,
		);
		const residue = await orInvalid(
			"canary residue check",
			() => canaryResidue(locations),
			undefined,
		);
		if (residue !== undefined) {
			invalidReasons.push(residue);
		}
		const treeChange = treeChangeReason(
			statusBefore,
			await orInvalid(
				"tree check",
				() => readStatus(locations.repositoryRoot),
				statusBefore,
			),
		);
		if (treeChange !== undefined) {
			invalidReasons.push(treeChange);
		}
		const finishedAt = new Date();
		const versions = await orInvalid(
			"environment check",
			() => collectEnvironment(locations, browser),
			unknownEnvironment,
		);
		const deviceDescriptions = describeDevices(devicesOf(targets));
		if (interruption.signal.aborted) {
			invalidReasons.push(errorMessage(interruption.signal.reason));
		}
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
			unstable: unstableCaptures.toSorted((left, right) =>
				left.file.localeCompare(right.file),
			),
			flags: countFlags(flags),
			errors: {
				groups: groups.length,
				occurrences: groups.reduce(
					(sum, group) => sum + group.occurrences.length,
					0,
				),
			},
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
		const reportFile = join(runFolder, "report.html");
		await writeFile(
			reportFile,
			renderReport((await readReportData(runFolder)).data),
		);
		console.log(`report: ${reportFile}`);
		if (selected.length > 0) {
			console.log(`${describeCounts()} in ${runFolder}`);
			console.log(`unstable captures: ${unstableCaptures.length}`);
			console.log(`automatic findings: ${autoFindings.length}`);
			console.log(
				`flags: ${Object.entries(manifest.flags)
					.map(([kind, count]) => `${kind} ${count}`)
					.join(", ")}`,
			);
		}
		if (!manifest.valid) {
			console.error(invalidReasons.join("\n"));
			process.exitCode = usageFailure ? 2 : 1;
		}
	}
}

async function orInvalid<Value>(
	description: string,
	action: () => Promise<Value>,
	fallback: Value,
): Promise<Value> {
	try {
		return await action();
	} catch (error) {
		invalidReasons.push(`${description} failed: ${errorMessage(error)}`);
		return fallback;
	}
}

function errorMessage(error: unknown): string {
	return error instanceof Error ? error.message : String(error);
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
		events.push(...probePass.startupEvents);
		const readbackFailures = readbackReasons(readback);
		invalidReasons.push(...readbackFailures);
		if (readbackFailures.length > 0) {
			return false;
		}
		canaryEvents = await runCanaryPass(browser, server.url, events);
		for (const device of devices) {
			const welcomeHashes = probePass.welcomeHashes.get(device.slug);
			if (welcomeHashes === undefined) {
				throw new Error(`no welcome page reference for ${device.label}`);
			}
			await runWorkers(
				targets.filter((target) => target.device === device),
				workerCount,
				async () => {
					const capturePage = await openCapturePage(
						browser,
						server.url,
						device,
						events,
					);
					return {
						async work(target: CaptureTarget) {
							const { image, problems, unstableReason } = await captureUseCase(
								capturePage,
								target,
								welcomeHashes,
							);
							const file = captureFileName(target);
							if (unstableReason !== undefined) {
								unstableCaptures.push({ file, reason: unstableReason });
							}
							await writeFile(join(runFolder, "captures", file), image);
							hashedCaptures.push({ target, file, sha256: hashImage(image) });
							captureFlagList.push(...captureFlags(target, file, image));
							if (problems.length > 0) {
								captureProblems.push({ file, problems });
							}
							writtenCaptures.set(
								target.path,
								(writtenCaptures.get(target.path) ?? 0) + 1,
							);
						},
						close: () => capturePage.page.context().close(),
					};
				},
			);
		}
		await collectFullReports(browser, server.url);
		return true;
	} finally {
		await closeServer();
	}
}

function onceOnly<Value>(action: () => Promise<Value>): () => Promise<Value> {
	let started: Promise<Value> | undefined;
	return () => {
		started ??= action();
		return started;
	};
}

async function runCleanups(): Promise<void> {
	for (
		let cleanup = cleanups.pop();
		cleanup !== undefined;
		cleanup = cleanups.pop()
	) {
		try {
			await cleanup();
		} catch (error) {
			console.error(`cleanup failed: ${errorMessage(error)}`);
		}
	}
}

function handleSignal(signal: NodeJS.Signals): void {
	if (interruption.signal.aborted) {
		void terminateChildren().finally(() => process.exit(130));
		return;
	}
	interruption.abort(new Error(`interrupted by ${signal}`));
}

async function collectFullReports(
	browser: Browser,
	baseUrl: string,
): Promise<void> {
	const firstTargets = new Map<string, CaptureTarget>();
	for (const event of realEvents()) {
		const key = errorKey(event);
		if (
			(event.kind === "overflow" || event.kind === "exception") &&
			!firstTargets.has(key)
		) {
			firstTargets.set(key, event.target);
		}
	}
	for (const [key, target] of firstTargets) {
		fullReports.set(key, await rerunWithFullReport(browser, baseUrl, target));
	}
}

function realEvents(): TargetedErrorEvent[] {
	return events
		.filter(isTargeted)
		.filter((event) => !isCanaryPath(event.target.path));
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
