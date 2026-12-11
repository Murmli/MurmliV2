import { resolve } from "node:path";

export type Locations = {
	toolDirectory: string;
	widgetbookDirectory: string;
	repositoryRoot: string;
	webBuildDirectory: string;
	reviewOutputDirectory: string;
	generatedDirectoriesFile: string;
	canarySourceFile: string;
	canaryTargetFile: string;
	canaryTargetDirectory: string;
	lockFile: string;
};

export function resolveLocations(): Locations {
	const toolDirectory = resolve(import.meta.dirname, "..");
	const widgetbookDirectory = resolve(toolDirectory, "../..");
	return {
		toolDirectory,
		widgetbookDirectory,
		repositoryRoot: resolve(widgetbookDirectory, "../.."),
		webBuildDirectory: resolve(widgetbookDirectory, "build/review-web"),
		reviewOutputDirectory: resolve(widgetbookDirectory, "build/review"),
		generatedDirectoriesFile: resolve(
			widgetbookDirectory,
			"lib/main.directories.g.dart",
		),
		canarySourceFile: resolve(toolDirectory, "canary/canary_use_cases.dart"),
		canaryTargetFile: resolve(
			widgetbookDirectory,
			"lib/use_cases/review/canary_use_cases.g.dart",
		),
		canaryTargetDirectory: resolve(widgetbookDirectory, "lib/use_cases/review"),
		lockFile: resolve(widgetbookDirectory, "build/review/.lock"),
	};
}
