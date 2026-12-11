import {
	copyFile,
	mkdir,
	readdir,
	readFile,
	rm,
	rmdir,
	stat,
} from "node:fs/promises";
import type { UseCase } from "./enumeration.ts";
import type { Locations } from "./locations.ts";

export const canaryPaths = {
	overflow: "review/canary/row/overflow",
	exception: "review/canary/column/exception",
	async: "review/canary/text/async",
	probe: "review/canary/text/probe",
} as const;

export type CanaryReport = {
	installed: boolean;
	removed: boolean;
	pathsInBuild: string[];
};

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
