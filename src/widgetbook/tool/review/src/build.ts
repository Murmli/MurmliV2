import type { Locations } from "./locations.ts";
import { runCommand } from "./process.ts";

export async function buildWidgetbook(
	locations: Locations,
	useCasesFile: string,
): Promise<void> {
	const cwd = locations.widgetbookDirectory;
	await timed("build_runner", () =>
		runCommand("fvm", ["dart", "run", "build_runner", "build"], { cwd }),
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
}

async function timed(
	name: string,
	action: () => Promise<unknown>,
): Promise<void> {
	const start = performance.now();
	await action();
	console.log(`${name}: ${((performance.now() - start) / 1000).toFixed(1)} s`);
}
