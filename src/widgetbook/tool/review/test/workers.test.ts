import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { runWorkers } from "../src/workers.ts";

type Recorder = { processed: number[]; created: number; closed: number };

function recorder(failOn?: number) {
	const state: Recorder = { processed: [], created: 0, closed: 0 };
	const createWorker = async () => {
		state.created += 1;
		return {
			async work(item: number) {
				await new Promise((resolve) => setImmediate(resolve));
				if (item === failOn) {
					throw new Error(`item ${item} failed`);
				}
				state.processed.push(item);
			},
			async close() {
				state.closed += 1;
			},
		};
	};
	return { state, createWorker };
}

const items = [1, 2, 3, 4, 5, 6, 7];

describe("runWorkers", () => {
	for (const workerCount of [1, 3]) {
		test(`${workerCount} worker(s) process every item exactly once and close`, async () => {
			const { state, createWorker } = recorder();

			await runWorkers(items, workerCount, createWorker);

			assert.deepEqual([...state.processed].sort(), items);
			assert.equal(state.created, workerCount);
			assert.equal(state.closed, workerCount);
		});
	}

	test("more workers than items create only as many workers as items and process each item once", async () => {
		const { state, createWorker } = recorder();

		await runWorkers([1, 2], 6, createWorker);

		assert.deepEqual([...state.processed].sort(), [1, 2]);
		assert.equal(state.created, 2);
		assert.equal(state.closed, 2);
	});

	test("a failing item rejects with its error after every worker closed", async () => {
		const { state, createWorker } = recorder(3);

		await assert.rejects(
			runWorkers(items, 3, createWorker),
			new Error("item 3 failed"),
		);

		assert.equal(state.closed, state.created);
		assert.equal(state.created, 3);
	});

	test("a worker that fails to open rejects while the other workers close", async () => {
		const { state, createWorker } = recorder();
		let attempts = 0;

		await assert.rejects(
			runWorkers(items, 3, async () => {
				attempts += 1;
				if (attempts === 2) {
					throw new Error("page did not open");
				}
				return createWorker();
			}),
			new Error("page did not open"),
		);

		assert.equal(state.closed, state.created);
	});

	test("no items create no workers", async () => {
		const { state, createWorker } = recorder();

		await runWorkers([], 3, createWorker);

		assert.equal(state.created, 0);
	});
});
