import { mkdir, readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { chromium } from "playwright";
import { parseArguments, usage } from "./arguments.ts";
import { buildWidgetbook } from "./build.ts";
import { captureFileName, captureUseCase, openCapturePage } from "./capture.ts";
import { languages, phoneDevices, themes } from "./devices.ts";
import { countGeneratedUseCases, parseUseCases } from "./enumeration.ts";
import { resolveLocations } from "./locations.ts";
import { startServer } from "./server.ts";

const parsed = parseArguments(process.argv.slice(2));
if ("error" in parsed) {
	console.error(`${parsed.error}\n${usage}`);
	process.exit(2);
}

const locations = resolveLocations();
const [device] = phoneDevices;
const [theme] = themes;
const [language] = languages;

const runDirectory = join(
	locations.reviewOutputDirectory,
	new Date().toISOString().replaceAll(":", "-"),
);
const capturesDirectory = join(runDirectory, "captures");
const useCasesFile = join(runDirectory, "use-cases.json");
await mkdir(capturesDirectory, { recursive: true });

try {
	await buildWidgetbook(locations, useCasesFile);
	const useCases = parseUseCases(await readFile(useCasesFile, "utf8"));
	const generatedCount = countGeneratedUseCases(
		await readFile(locations.generatedDirectoriesFile, "utf8"),
	);
	if (generatedCount !== useCases.length) {
		throw new Error(
			`The enumeration lists ${useCases.length} use cases, the generated directories ${generatedCount}.`,
		);
	}
	const selected = useCases.filter((useCase) =>
		useCase.path.startsWith(parsed.pathPrefix),
	);
	if (selected.length === 0) {
		console.error(`No use case path starts with ${parsed.pathPrefix}.`);
		process.exitCode = 2;
	} else {
		await capture(selected.map((useCase) => useCase.path));
		await writeFile(
			join(runDirectory, "manifest.json"),
			JSON.stringify(
				{
					buildMode: "debug",
					pathPrefix: parsed.pathPrefix,
					device: device.label,
					theme,
					language,
					useCases: selected,
				},
				null,
				2,
			),
		);
		console.log(`${selected.length} captures in ${runDirectory}`);
	}
} catch (error) {
	console.error(error instanceof Error ? error.message : error);
	process.exitCode = 1;
}

async function capture(paths: readonly string[]): Promise<void> {
	const server = await startServer(locations.webBuildDirectory);
	const browser = await chromium.launch();
	try {
		const page = await openCapturePage(browser, server.url, device);
		for (const path of paths) {
			const target = { path, device, theme, language };
			await writeFile(
				join(capturesDirectory, captureFileName(target)),
				await captureUseCase(page, target),
			);
		}
	} finally {
		await browser.close();
		await server.close();
	}
}
