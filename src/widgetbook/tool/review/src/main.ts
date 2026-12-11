import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { chromium } from "playwright";
import { parseArguments, usage } from "./arguments.ts";
import { buildWidgetbook } from "./build.ts";
import { captureFileName, captureUseCase, openCapturePage } from "./capture.ts";
import { languages, phoneDevices, themes } from "./devices.ts";
import { countGeneratedUseCases, parseUseCases } from "./enumeration.ts";
import { readHead, readStatus } from "./git.ts";
import { selectUseCases, unassignedPaths } from "./groups.ts";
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
import { createRunFolder, runFolderName } from "./run-folder.ts";
import { startServer } from "./server.ts";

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
const devices = [phoneDevices[0]];
const [theme] = themes;
const [language] = languages;

const sha = await readHead(locations.repositoryRoot);
const statusBefore = await readStatus(locations.repositoryRoot);
const runId = runFolderName(startedAt, sha);
const runFolder = await createRunFolder(locations.reviewOutputDirectory, runId);
const useCasesFile = join(runFolder, "use-cases.json");

const invalidReasons: string[] = [];
let usageFailure = false;
let selected: { path: string; name: string }[] = [];
let captured = 0;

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
			await capture(selected.map((useCase) => useCase.path));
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
	const deviceDescriptions = describeDevices(devices);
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
			theme,
			language,
			useCases: selected,
		},
		devices: deviceDescriptions,
		expected: selected.length,
		captured,
		environmentFingerprint: environmentFingerprint(
			versions,
			deviceDescriptions,
		),
		valid: invalidReasons.length === 0,
		invalidReasons,
	};
	await writeManifest(runFolder, manifest);
	if (manifest.valid) {
		console.log(`${captured} captures in ${runFolder}`);
	} else {
		console.error(invalidReasons.join("\n"));
		process.exitCode = usageFailure ? 2 : 1;
	}
}

async function capture(paths: readonly string[]): Promise<void> {
	const [device] = devices;
	const server = await startServer(locations.webBuildDirectory);
	try {
		const page = await openCapturePage(browser, server.url, device);
		for (const path of paths) {
			const target = { path, device, theme, language };
			await writeFile(
				join(runFolder, "captures", captureFileName(target)),
				await captureUseCase(page, target),
			);
			captured += 1;
		}
	} finally {
		await server.close();
	}
}
