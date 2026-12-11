import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { captureFileName } from "../src/capture.ts";
import { captureJobs } from "../src/jobs.ts";

const atomsUseCase = { path: "components/badges/default", name: "Default" };
const foundationsUseCase = {
	path: "foundations/colors/default",
	name: "Default",
};

describe("captureJobs", () => {
	test("an atoms use case yields 12 targets on the three phones in both themes and languages", () => {
		const targets = captureJobs([atomsUseCase]);

		assert.equal(targets.length, 12);
		assert.deepEqual(
			[...new Set(targets.map((target) => target.device.label))],
			["iPhone 13", "Samsung Galaxy S20", "iPhone SE"],
		);
		assert.deepEqual(
			[
				...new Set(
					targets.map((target) => `${target.theme}-${target.language}`),
				),
			].sort(),
			["Dark-de", "Dark-en", "Light-de", "Light-en"],
		);
	});

	test("a foundations use case yields 16 targets including the None viewport", () => {
		const targets = captureJobs([foundationsUseCase]);

		assert.equal(targets.length, 16);
		assert.equal(
			targets.filter((target) => target.device.label === "None").length,
			4,
		);
	});

	test("None applies only to the foundations use case in a mixed selection", () => {
		const targets = captureJobs([atomsUseCase, foundationsUseCase]);

		assert.equal(targets.length, 28);
		assert.ok(
			targets
				.filter((target) => target.device.label === "None")
				.every((target) => target.path === foundationsUseCase.path),
		);
	});

	test("targets are ordered by device, then use case, then theme, then language", () => {
		const targets = captureJobs([atomsUseCase, foundationsUseCase]);

		assert.deepEqual(
			targets
				.slice(0, 5)
				.map((target) => [target.path, target.theme, target.language]),
			[
				[atomsUseCase.path, "Light", "de"],
				[atomsUseCase.path, "Light", "en"],
				[atomsUseCase.path, "Dark", "de"],
				[atomsUseCase.path, "Dark", "en"],
				[foundationsUseCase.path, "Light", "de"],
			],
		);
		assert.equal(targets[0].device.label, "iPhone 13");
		assert.equal(targets.at(-1)?.device.label, "None");
	});

	test("every target has a distinct capture file name", () => {
		const names = captureJobs([atomsUseCase, foundationsUseCase]).map(
			captureFileName,
		);

		assert.equal(new Set(names).size, names.length);
	});

	test("no use cases yield no targets", () => {
		assert.deepEqual(captureJobs([]), []);
	});
});
