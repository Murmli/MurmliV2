import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdir, mkdtemp, rm, utimes, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";
import { acquireLock } from "../src/lock.ts";

const now = new Date("2026-12-11T19:30:05.123Z");

async function withLockFile(
	body: (lockFile: string) => Promise<void>,
): Promise<void> {
	const directory = await mkdtemp(join(tmpdir(), "review-lock-"));
	try {
		await body(join(directory, "build/review/.lock"));
	} finally {
		await rm(directory, { recursive: true, force: true });
	}
}

describe("acquireLock", () => {
	test("a free path is locked and release frees it", async () => {
		await withLockFile(async (lockFile) => {
			const lock = await acquireLock(lockFile, now);
			assert.equal(existsSync(lockFile), true);

			await lock.release();

			assert.equal(existsSync(lockFile), false);
		});
	});

	test("a second acquire while the first is held throws an error naming the holder pid", async () => {
		await withLockFile(async (lockFile) => {
			const lock = await acquireLock(lockFile, now);

			await assert.rejects(
				acquireLock(lockFile, now),
				new RegExp(`pid ${process.pid}\\b`),
			);

			await lock.release();
		});
	});

	test("the path can be acquired again after release", async () => {
		await withLockFile(async (lockFile) => {
			await (await acquireLock(lockFile, now)).release();

			const lock = await acquireLock(lockFile, now);

			await lock.release();
		});
	});

	test("a lock of an exited process is replaced", async () => {
		await withLockFile(async (lockFile) => {
			const exited = spawnSync(process.execPath, ["--eval", ""]);
			await mkdir(dirname(lockFile), { recursive: true });
			await writeFile(lockFile, holderText(exited.pid, now));

			const lock = await acquireLock(lockFile, now);

			assert.equal(existsSync(`${lockFile}.takeover`), false);
			await lock.release();
		});
	});

	test("a lock of a live pid that started more than an hour ago is replaced because the pid may be reused", async () => {
		await withLockFile(async (lockFile) => {
			await mkdir(dirname(lockFile), { recursive: true });
			await writeFile(
				lockFile,
				holderText(process.pid, new Date(now.getTime() - 2 * 60 * 60 * 1000)),
			);

			const lock = await acquireLock(lockFile, now);

			await lock.release();
		});
	});

	test("a held lock names its path so that it can be deleted by hand", async () => {
		await withLockFile(async (lockFile) => {
			const lock = await acquireLock(lockFile, now);

			await assert.rejects(
				acquireLock(lockFile, now),
				new RegExp(`delete ${lockFile.replaceAll("\\", "\\\\")}`),
			);

			await lock.release();
		});
	});

	test("an empty lock file that was just written is not replaced", async () => {
		await withLockFile(async (lockFile) => {
			await mkdir(dirname(lockFile), { recursive: true });
			await writeFile(lockFile, "");
			await utimes(lockFile, now, now);

			await assert.rejects(acquireLock(lockFile, now), /no readable holder/);
		});
	});

	test("an unreadable lock file older than the grace period is replaced", async () => {
		await withLockFile(async (lockFile) => {
			await mkdir(dirname(lockFile), { recursive: true });
			await writeFile(lockFile, "not json");
			const old = new Date(now.getTime() - 60 * 1000);
			await utimes(lockFile, old, old);

			const lock = await acquireLock(lockFile, now);

			await lock.release();
		});
	});

	test("concurrent takeovers of a stale lock leave exactly one holder", async () => {
		await withLockFile(async (lockFile) => {
			const exited = spawnSync(process.execPath, ["--eval", ""]);
			await mkdir(dirname(lockFile), { recursive: true });
			await writeFile(lockFile, holderText(exited.pid, now));

			const results = await Promise.allSettled(
				Array.from({ length: 6 }, () => acquireLock(lockFile, now)),
			);

			assert.equal(
				results.filter((result) => result.status === "fulfilled").length,
				1,
			);
			assert.equal(existsSync(`${lockFile}.takeover`), false);
		});
	});

	test("release leaves a lock that another run took over", async () => {
		await withLockFile(async (lockFile) => {
			const lock = await acquireLock(lockFile, now);
			await writeFile(lockFile, holderText(process.pid + 1, now));

			await lock.release();

			assert.equal(existsSync(lockFile), true);
		});
	});
});

function holderText(pid: number | undefined, startedAt: Date): string {
	return JSON.stringify({ pid, startedAt: startedAt.toISOString() });
}
