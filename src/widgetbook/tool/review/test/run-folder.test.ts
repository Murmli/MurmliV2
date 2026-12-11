import assert from "node:assert/strict";
import { mkdir, mkdtemp, readdir, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { createRunFolder, runFolderName } from "../src/run-folder.ts";

test("runFolderName formats the UTC time without milliseconds and the first seven characters of the SHA", () => {
	const name = runFolderName(
		new Date("2026-12-11T19:30:05.123Z"),
		"ab12cd3ef4567890ab12cd3ef4567890ab12cd3e",
	);

	assert.equal(name, "2026-12-11T19-30-05Z-ab12cd3");
});

test("createRunFolder creates the captures folder and keeps an older run folder", async () => {
	const reviewOutputDirectory = await mkdtemp(join(tmpdir(), "review-runs-"));
	try {
		await mkdir(join(reviewOutputDirectory, "older-run"));

		const runFolder = await createRunFolder(
			reviewOutputDirectory,
			"2026-12-11T19-30-05Z-ab12cd3",
		);

		assert.equal(
			runFolder,
			join(reviewOutputDirectory, "2026-12-11T19-30-05Z-ab12cd3"),
		);
		assert.deepEqual(await readdir(runFolder), ["captures"]);
		assert.deepEqual((await readdir(reviewOutputDirectory)).sort(), [
			"2026-12-11T19-30-05Z-ab12cd3",
			"older-run",
		]);
	} finally {
		await rm(reviewOutputDirectory, { recursive: true });
	}
});
