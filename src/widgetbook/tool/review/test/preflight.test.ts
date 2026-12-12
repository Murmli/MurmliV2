import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { resolveLocations } from "../src/locations.ts";
import { checkPrerequisites } from "../src/preflight.ts";

test("checkPrerequisites returns no message for the real locations of the tool", async () => {
	assert.deepEqual(await checkPrerequisites(resolveLocations()), []);
});

test("checkPrerequisites names the fixing command for missing generated files and package config", async () => {
	const emptyDirectory = await mkdtemp(join(tmpdir(), "review-preflight-"));
	try {
		const messages = await checkPrerequisites({
			...resolveLocations(),
			repositoryRoot: emptyDirectory,
			widgetbookDirectory: emptyDirectory,
		});

		assert.equal(messages.length, 2);
		assert.ok(
			messages[0].includes("fvm dart run build_runner build in src/app"),
		);
		assert.ok(messages[1].includes("fvm flutter pub get in src/widgetbook"));
	} finally {
		await rm(emptyDirectory, { recursive: true });
	}
});
