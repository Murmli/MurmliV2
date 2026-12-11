import assert from "node:assert/strict";
import { test } from "node:test";
import { captureStable, waitForIdle } from "../src/stability.ts";

function scriptedSteps(images: string[]) {
	const advances: number[] = [];
	let nextImage = 0;
	return {
		advances,
		runFor: async (milliseconds: number) => {
			advances.push(milliseconds);
		},
		screenshot: async () => Buffer.from(images[nextImage++]),
	};
}

test("captureStable returns the second image as stable when both screenshots are equal", async () => {
	const steps = scriptedSteps(["A", "A"]);

	const result = await captureStable(steps);

	assert.equal(result.stable, true);
	assert.equal(result.image.toString(), "A");
	assert.deepEqual(steps.advances, [100]);
});

test("captureStable retries once after 2000 ms and returns the last image as stable when the retry pair is equal", async () => {
	const steps = scriptedSteps(["A", "B", "C", "C"]);

	const result = await captureStable(steps);

	assert.equal(result.stable, true);
	assert.equal(result.image.toString(), "C");
	assert.deepEqual(steps.advances, [100, 2000, 100]);
});

test("captureStable returns the last image as unstable when the retry pair differs as well", async () => {
	const steps = scriptedSteps(["A", "B", "C", "D"]);

	const result = await captureStable(steps);

	assert.equal(result.stable, false);
	assert.equal(result.image.toString(), "D");
	assert.deepEqual(steps.advances, [100, 2000, 100]);
});

test("waitForIdle returns true at once when no request is in flight", async () => {
	assert.equal(await waitForIdle({ inFlight: () => 0 }, 1000), true);
});

test("waitForIdle returns true when the requests drain before the timeout", async () => {
	let remaining = 2;

	const idle = await waitForIdle({ inFlight: () => remaining-- }, 2000);

	assert.equal(idle, true);
});

test("waitForIdle returns false after the timeout when requests never drain", async () => {
	assert.equal(await waitForIdle({ inFlight: () => 1 }, 120), false);
});
