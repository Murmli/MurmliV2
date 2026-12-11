import { resolve } from "node:path";

export type Locations = {
	toolDirectory: string;
	widgetbookDirectory: string;
	repositoryRoot: string;
	webBuildDirectory: string;
	reviewOutputDirectory: string;
	generatedDirectoriesFile: string;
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
	};
}
