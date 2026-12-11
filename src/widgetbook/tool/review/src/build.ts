import { readFile } from "node:fs/promises";
import { type CanaryReport, installCanary, removeCanary } from "./canary.ts";
import { countGeneratedUseCases } from "./enumeration.ts";
import type { Locations } from "./locations.ts";
import { runCommand } from "./process.ts";

export async function buildWidgetbook(
	locations: Locations,
	useCasesFile: string,
	canary: CanaryReport,
): Promise<number> {
	const cwd = locations.widgetbookDirectory;
	try {
		await installCanary(locations);
		canary.installed = true;
		await runBuildRunner(locations);
		const generatedCount = countGeneratedUseCases(
			await readFile(locations.generatedDirectoriesFile, "utf8"),
		);
		await timed("enumerate use cases", () =>
			runCommand(
				"fvm",
				["flutter", "test", "tool/review/enumerate_use_cases.dart"],
				{ cwd, env: { REVIEW_USE_CASES_FILE: useCasesFile } },
			),
		);
		await timed("web build", () =>
			runCommand(
				"fvm",
				[
					"flutter",
					"build",
					"web",
					"--debug",
					"--no-web-resources-cdn",
					"--base-href",
					"/",
					"--output",
					"build/review-web",
				],
				{ cwd },
			),
		);
		return generatedCount;
	} finally {
		canary.removed = await removeCanary(locations);
		if (canary.removed) {
			await runBuildRunner(locations);
		}
	}
}

export async function runBuildRunner(locations: Locations): Promise<void> {
	await timed("build_runner", () =>
		runCommand("fvm", ["dart", "run", "build_runner", "build"], {
			cwd: locations.widgetbookDirectory,
		}),
	);
}

async function timed(
	name: string,
	action: () => Promise<unknown>,
): Promise<void> {
	const start = performance.now();
	await action();
	console.log(`${name}: ${((performance.now() - start) / 1000).toFixed(1)} s`);
}
