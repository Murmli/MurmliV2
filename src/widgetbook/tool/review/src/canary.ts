import {
	copyFile,
	mkdir,
	readdir,
	readFile,
	rm,
	rmdir,
	stat,
} from "node:fs/promises";
import type { Browser } from "playwright";
import { captureUseCase, openCapturePage } from "./capture.ts";
import { languages, phoneDevices, themes } from "./devices.ts";
import type { UseCase } from "./enumeration.ts";
import type { ErrorEvent } from "./errors.ts";
import type { Locations } from "./locations.ts";

export const canaryPaths = {
	overflow: "review/canary/row/overflow",
	exception: "review/canary/column/exception",
	async: "review/canary/text/async",
	probe: "review/canary/text/probe",
} as const;

export type CanaryName = "overflow" | "exception" | "async";

export type CanaryDetection = Record<CanaryName, boolean>;

export type CanaryEvents = Record<CanaryName, ErrorEvent[]>;

export type CanaryReport = {
	installed: boolean;
	removed: boolean;
	pathsInBuild: string[];
	detected: CanaryDetection;
};

export const canaryNames: readonly CanaryName[] = [
	"overflow",
	"exception",
	"async",
];

const exceptionCanaryText = "canary build exception";

const canaryPrefix = "review/";

export function isCanaryPath(path: string): boolean {
	return path.startsWith(canaryPrefix);
}

export function partitionUseCases(useCases: readonly UseCase[]): {
	canary: UseCase[];
	real: UseCase[];
} {
	return {
		canary: useCases.filter((useCase) => isCanaryPath(useCase.path)),
		real: useCases.filter((useCase) => !isCanaryPath(useCase.path)),
	};
}

export function assessCanary(events: CanaryEvents): CanaryDetection {
	return {
		overflow: events.overflow.some((event) => event.kind === "overflow"),
		exception: events.exception.some(
			(event) =>
				event.kind === "exception" && event.text.includes(exceptionCanaryText),
		),
		async: events.async.some((event) => event.kind === "page-error"),
	};
}

export async function runCanaryPass(
	browser: Browser,
	baseUrl: string,
	events: ErrorEvent[],
): Promise<CanaryEvents> {
	const device = phoneDevices[0];
	const capturePage = await openCapturePage(browser, baseUrl, device, events);
	try {
		for (const name of canaryNames) {
			await captureUseCase(
				capturePage,
				{
					path: canaryPaths[name],
					device,
					theme: themes[0],
					language: languages[0],
				},
				new Set(),
			);
		}
	} finally {
		await capturePage.page.context().close();
	}
	const eventsOf = (name: CanaryName): ErrorEvent[] =>
		events.filter((event) => event.target?.path === canaryPaths[name]);
	return {
		overflow: eventsOf("overflow"),
		exception: eventsOf("exception"),
		async: eventsOf("async"),
	};
}

export async function installCanary(locations: Locations): Promise<void> {
	await mkdir(locations.canaryTargetDirectory, { recursive: true });
	await copyFile(locations.canarySourceFile, locations.canaryTargetFile);
}

export async function removeCanary(locations: Locations): Promise<boolean> {
	const existed = await pathExists(locations.canaryTargetFile);
	await rm(locations.canaryTargetFile, { force: true });
	try {
		await rmdir(locations.canaryTargetDirectory);
	} catch (error) {
		if (!isErrorCode(error, "ENOENT", "ENOTEMPTY")) {
			throw error;
		}
	}
	return existed;
}

export async function canaryResidue(
	locations: Locations,
): Promise<string | undefined> {
	const files = await readdir(locations.canaryTargetDirectory).catch(
		(error: unknown) => {
			if (isErrorCode(error, "ENOENT")) {
				return [];
			}
			throw error;
		},
	);
	const generated = await readFile(locations.generatedDirectoriesFile, "utf8");
	return files.length > 0 || generated.includes("review/canary")
		? "canary left in the generated tree"
		: undefined;
}

async function pathExists(path: string): Promise<boolean> {
	return stat(path).then(
		() => true,
		(error: unknown) => {
			if (isErrorCode(error, "ENOENT")) {
				return false;
			}
			throw error;
		},
	);
}

function isErrorCode(error: unknown, ...codes: string[]): boolean {
	return (
		error instanceof Error &&
		"code" in error &&
		typeof error.code === "string" &&
		codes.includes(error.code)
	);
}
