import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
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
			const first = await acquireLock(lockFile, now);
			await first.release();
			await writeFile(lockFile, JSON.stringify({ pid: exited.pid }));

			const lock = await acquireLock(lockFile, now);

			await lock.release();
		});
	});

	test("a lock file without a readable pid is not replaced", async () => {
		await withLockFile(async (lockFile) => {
			const first = await acquireLock(lockFile, now);
			await first.release();
			await writeFile(lockFile, "not json");

			await assert.rejects(acquireLock(lockFile, now), /Another review run/);
		});
	});
});
