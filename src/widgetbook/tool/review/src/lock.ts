import { mkdir, readFile, rm, stat, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import { setTimeout as delay } from "node:timers/promises";

const attempts = 3;
const retryDelayMilliseconds = 100;
const maximumRunAgeMilliseconds = 60 * 60 * 1000;
const unreadableGraceMilliseconds = 10 * 1000;

type Holder =
	| { kind: "missing" }
	| { kind: "unreadable"; text: string; ageMilliseconds: number }
	| { kind: "readable"; text: string; pid: number; ageMilliseconds: number };

export async function acquireLock(
	lockFile: string,
	now: Date,
): Promise<{ release(): Promise<void> }> {
	await mkdir(dirname(lockFile), { recursive: true });
	const content = JSON.stringify({
		pid: process.pid,
		startedAt: now.toISOString(),
	});
	const takeoverGuard = `${lockFile}.takeover`;
	for (let attempt = 0; attempt < attempts; attempt++) {
		try {
			await writeFile(lockFile, content, { flag: "wx" });
			return { release: () => releaseIfOwned(lockFile, content) };
		} catch (error) {
			if (!hasCode(error, "EEXIST")) {
				throw error;
			}
		}
		const holder = await readHolder(lockFile, now);
		if (holder.kind === "missing") {
			continue;
		}
		if (!isStale(holder)) {
			throw new Error(heldMessage(lockFile, holder));
		}
		if (!(await removeStaleLock(lockFile, takeoverGuard, holder.text))) {
			await delay(retryDelayMilliseconds);
		}
	}
	throw new Error(
		`The lock ${lockFile} could not be acquired. If no review is running, delete ${lockFile} and ${takeoverGuard}.`,
	);
}

async function releaseIfOwned(
	lockFile: string,
	content: string,
): Promise<void> {
	if ((await readText(lockFile)) === content) {
		await rm(lockFile, { force: true });
	}
}

// The guard serializes takeovers, and a lock is only removed while it still
// holds the text that was judged stale, so a lock created by a faster process
// is never deleted.
async function removeStaleLock(
	lockFile: string,
	takeoverGuard: string,
	staleText: string,
): Promise<boolean> {
	try {
		await writeFile(takeoverGuard, String(process.pid), { flag: "wx" });
	} catch (error) {
		if (hasCode(error, "EEXIST")) {
			return false;
		}
		throw error;
	}
	try {
		if ((await readText(lockFile)) === staleText) {
			await rm(lockFile, { force: true });
		}
		return true;
	} finally {
		await rm(takeoverGuard, { force: true });
	}
}

function isStale(holder: Exclude<Holder, { kind: "missing" }>): boolean {
	if (holder.kind === "unreadable") {
		return holder.ageMilliseconds > unreadableGraceMilliseconds;
	}
	return (
		!isAlive(holder.pid) || holder.ageMilliseconds > maximumRunAgeMilliseconds
	);
}

function heldMessage(
	lockFile: string,
	holder: Exclude<Holder, { kind: "missing" }>,
): string {
	const way = `If no review is running, delete ${lockFile}.`;
	return holder.kind === "readable"
		? `Another review run holds ${lockFile} (pid ${holder.pid}). Wait for it to finish. ${way}`
		: `The lock file ${lockFile} has no readable holder. ${way}`;
}

async function readHolder(lockFile: string, now: Date): Promise<Holder> {
	let text: string;
	let modifiedAt: number;
	try {
		text = await readFile(lockFile, "utf8");
		modifiedAt = (await stat(lockFile)).mtimeMs;
	} catch (error) {
		return hasCode(error, "ENOENT")
			? { kind: "missing" }
			: { kind: "unreadable", text: "", ageMilliseconds: 0 };
	}
	const parsed = parseHolder(text);
	return parsed === undefined
		? {
				kind: "unreadable",
				text,
				ageMilliseconds: now.getTime() - modifiedAt,
			}
		: {
				kind: "readable",
				text,
				pid: parsed.pid,
				ageMilliseconds: now.getTime() - parsed.startedAt,
			};
}

function parseHolder(
	text: string,
): { pid: number; startedAt: number } | undefined {
	try {
		const parsed: unknown = JSON.parse(text);
		if (typeof parsed !== "object" || parsed === null) {
			return undefined;
		}
		const pid = "pid" in parsed ? parsed.pid : undefined;
		const startedAt =
			"startedAt" in parsed && typeof parsed.startedAt === "string"
				? Date.parse(parsed.startedAt)
				: Number.NaN;
		return typeof pid === "number" &&
			Number.isInteger(pid) &&
			pid > 0 &&
			!Number.isNaN(startedAt)
			? { pid, startedAt }
			: undefined;
	} catch {
		return undefined;
	}
}

async function readText(path: string): Promise<string | undefined> {
	try {
		return await readFile(path, "utf8");
	} catch (error) {
		if (hasCode(error, "ENOENT")) {
			return undefined;
		}
		throw error;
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
