import assert from "node:assert/strict";
import { test } from "node:test";
import { captureProblemsReason } from "../src/capture.ts";
import { readbackReasons } from "../src/readback.ts";

test("readbackReasons lists the failed combinations and skips successful ones", () => {
	const reasons = readbackReasons([
		{
			device: "iPhone 13",
			theme: "Dark",
			language: "en",
			ok: true,
			mismatches: [],
		},
		{
			device: "iPhone SE",
			theme: "Light",
			language: "de",
			ok: false,
			mismatches: ["width expected 375, got 390"],
		},
	]);

	assert.deepEqual(reasons, [
		"state read-back failed: iPhone SE/Light/de: width expected 375, got 390",
	]);
});

test("captureProblemsReason lists at most 20 files and counts the rest", () => {
	const problems = Array.from({ length: 22 }, (_, index) => ({
		file: `capture-${index}.png`,
		problems: ["the image is the Widgetbook welcome page"],
	}));

	const reason = captureProblemsReason(problems);

	assert.ok(reason !== undefined);
	assert.ok(reason.startsWith("captures failed the state check: 22\n"));
	assert.ok(reason.includes("capture-19.png: "));
	assert.ok(!reason.includes("capture-20.png"));
	assert.ok(reason.endsWith("and 2 more"));
	assert.equal(captureProblemsReason([]), undefined);
});
