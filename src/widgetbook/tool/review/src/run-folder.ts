import { mkdir } from "node:fs/promises";
import { join } from "node:path";

const shortShaLength = 7;

export function runFolderName(now: Date, sha: string): string {
	const timestamp = now.toISOString().slice(0, 19).replaceAll(":", "-");
	return `${timestamp}Z-${sha.slice(0, shortShaLength)}`;
}

export async function createRunFolder(
	reviewOutputDirectory: string,
	name: string,
): Promise<string> {
	const runFolder = join(reviewOutputDirectory, name);
	await mkdir(join(runFolder, "captures"), { recursive: true });
	return runFolder;
}
