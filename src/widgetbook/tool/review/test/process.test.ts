import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { runCommand, terminateChildren } from "../src/process.ts";

const idleForOneMinute = ["--eval", "setTimeout(() => {}, 60_000)"];

describe("terminateChildren", () => {
	test("a running command fails once its process is terminated", async () => {
		const running = runCommand(process.execPath, idleForOneMinute, {
			cwd: process.cwd(),
		});
		const rejected = assert.rejects(running, /failed with exit code/);

		await terminateChildren();

		await rejected;
	});

	test("without running commands it resolves immediately", async () => {
		await terminateChildren();
	});

	test("a command that already finished is not affected", async () => {
		const output = await runCommand(
			process.execPath,
			["--eval", "console.log('done')"],
			{ cwd: process.cwd() },
		);

		await terminateChildren();

		assert.equal(output.trim(), "done");
	});
});
