import { runCommand } from "./process.ts";

export async function readHead(repositoryRoot: string): Promise<string> {
	const output = await runCommand("git", ["rev-parse", "HEAD"], {
		cwd: repositoryRoot,
	});
	return output.trim();
}

export function readStatus(repositoryRoot: string): Promise<string> {
	return runCommand(
		"git",
		["status", "--porcelain=v1", "--untracked-files=all"],
		{ cwd: repositoryRoot },
	);
}
