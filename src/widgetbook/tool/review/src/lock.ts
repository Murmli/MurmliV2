import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { dirname } from "node:path";

const attempts = 3;

export async function acquireLock(
	lockFile: string,
	now: Date,
): Promise<{ release(): Promise<void> }> {
	await mkdir(dirname(lockFile), { recursive: true });
	const content = JSON.stringify({
		pid: process.pid,
		startedAt: now.toISOString(),
	});
	for (let attempt = 0; attempt < attempts; attempt++) {
		try {
			await writeFile(lockFile, content, { flag: "wx" });
			return { release: () => rm(lockFile, { force: true }) };
		} catch (error) {
			if (!hasCode(error, "EEXIST")) {
				throw error;
			}
		}
		const holder = await readHolder(lockFile);
		if (holder === "missing") {
			continue;
		}
		if (holder === "unreadable" || isAlive(holder)) {
			throw new Error(
				`Another review run holds ${lockFile}${holder === "unreadable" ? "" : ` (pid ${holder})`}. Wait for it to finish.`,
			);
		}
		await rm(lockFile, { force: true });
	}
	throw new Error(`The lock ${lockFile} could not be acquired.`);
}

async function readHolder(
	lockFile: string,
): Promise<number | "missing" | "unreadable"> {
	let text: string;
	try {
		text = await readFile(lockFile, "utf8");
	} catch (error) {
		return hasCode(error, "ENOENT") ? "missing" : "unreadable";
	}
	try {
		const parsed: unknown = JSON.parse(text);
		const pid =
			typeof parsed === "object" && parsed !== null && "pid" in parsed
				? parsed.pid
				: undefined;
		return typeof pid === "number" && Number.isInteger(pid) && pid > 0
			? pid
			: "unreadable";
	} catch {
		return "unreadable";
	}
}

function isAlive(pid: number): boolean {
	try {
		process.kill(pid, 0);
		return true;
	} catch (error) {
		return !hasCode(error, "ESRCH");
	}
}

function hasCode(error: unknown, code: string): boolean {
	return error instanceof Error && "code" in error && error.code === code;
}
