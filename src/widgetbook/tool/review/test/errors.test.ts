import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { phoneDevices } from "../src/devices.ts";
import { groupErrors, type TargetedErrorEvent } from "../src/errors.ts";
import { readConsoleFixture } from "./console-fixtures.ts";

describe("groupErrors", () => {
	const [iPhone13, , iPhoneSe] = phoneDevices;
	const overflow = (
		path: string,
		device: (typeof phoneDevices)[number],
		theme: string,
		language: string,
		amount = 200,
	): TargetedErrorEvent => ({
		kind: "overflow",
		text: `Another exception was thrown: A RenderFlex overflowed by ${amount} pixels on the right.`,
		target: { path, device, theme, language },
	});

	test("overflows of one use case in two states merge into one group with two occurrences", () => {
		const groups = groupErrors(
			[
				overflow("components/a/one", iPhone13, "Light", "de"),
				overflow("components/a/one", iPhoneSe, "Dark", "en", 96),
			],
			new Map(),
		);

		assert.equal(groups.length, 1);
		assert.deepEqual(
			groups[0].occurrences.map(({ device, theme, language }) => [
				device,
				theme,
				language,
			]),
			[
				["iPhone 13", "Light", "de"],
				["iPhone SE", "Dark", "en"],
			],
		);
	});

	test("the same overflow in two use cases merges into one group naming both use cases", () => {
		const groups = groupErrors(
			[
				overflow("components/a/one", iPhone13, "Light", "de"),
				overflow("components/a/two", iPhone13, "Light", "de", 80),
			],
			new Map(),
		);

		assert.equal(groups.length, 1);
		assert.deepEqual(
			groups[0].occurrences.map(({ useCase }) => useCase),
			["components/a/one", "components/a/two"],
		);
	});

	test("errors of different kinds with the same text stay separate groups", () => {
		const groups = groupErrors(
			[
				overflow("components/a/one", iPhone13, "Light", "de"),
				{
					...overflow("components/a/two", iPhone13, "Light", "de"),
					kind: "exception",
				},
			],
			new Map(),
		);

		assert.equal(groups.length, 2);
	});

	test("overflows of two use cases merge when both full reports name the same creation location", () => {
		const report = [
			"The following assertion was thrown during layout:",
			"A RenderFlex overflowed by 200 pixels on the right.",
			"",
			"The relevant error-causing widget was:",
			"  Row Row:file:///repo/src/app/lib/row.dart:42:9",
		].join("\n");

		const groups = groupErrors(
			[
				overflow("components/a/one", iPhone13, "Light", "de"),
				overflow("components/a/two", iPhone13, "Light", "de"),
			],
			new Map([
				[
					"overflow|A RenderFlex overflowed by # pixels on the right.",
					[report],
				],
			]),
		);

		assert.equal(groups.length, 1);
		assert.equal(groups[0].source, "file:///repo/src/app/lib/row.dart:42:9");
		assert.deepEqual(
			groups[0].occurrences.map(({ useCase }) => useCase),
			["components/a/one", "components/a/two"],
		);
	});

	test("a full report of another error is not attached to a group", () => {
		const groups = groupErrors(
			[
				{
					kind: "exception",
					text: "Another exception was thrown: Bad state: other",
					target: {
						path: "components/a/one",
						device: iPhone13,
						theme: "Light",
						language: "de",
					},
				},
			],
			new Map([
				[
					"exception|Bad state: other",
					[readConsoleFixture("overflow-full-report.txt")],
				],
			]),
		);

		assert.equal(groups[0].detail, undefined);
	});

	test("the full report of the group is picked among the reports of the rerun and a short repeat is not used", () => {
		const fullReport = [
			"The following StateError was thrown building Foo:",
			"Bad state: other",
			"",
			"The relevant error-causing widget was:",
			"  Foo Foo:file:///repo/src/app/lib/foo.dart:5:3",
		].join("\n");

		const groups = groupErrors(
			[
				{
					kind: "exception",
					text: "Another exception was thrown: Bad state: other",
					target: {
						path: "components/a/one",
						device: iPhone13,
						theme: "Light",
						language: "de",
					},
				},
			],
			new Map([
				[
					"exception|Bad state: other",
					[
						readConsoleFixture("overflow-full-report.txt"),
						"Another exception was thrown: Bad state: other",
						fullReport,
					],
				],
			]),
		);

		assert.equal(groups[0].detail, fullReport);
		assert.equal(groups[0].source, "file:///repo/src/app/lib/foo.dart:5:3");
	});

	test("the same capture reported twice counts once", () => {
		const event = overflow("components/a/one", iPhone13, "Light", "de");

		const groups = groupErrors([event, event], new Map());

		assert.equal(groups[0].occurrences.length, 1);
	});

	test("groups are ordered by kind and then summary", () => {
		const groups = groupErrors(
			[
				{
					...overflow("components/a/one", iPhone13, "Light", "de"),
					kind: "exception",
					text: "Another exception was thrown: Bad state: b",
				},
				overflow("components/a/two", iPhone13, "Light", "de"),
				{
					...overflow("components/a/three", iPhone13, "Light", "de"),
					kind: "exception",
					text: "Another exception was thrown: Bad state: a",
				},
			],
			new Map(),
		);

		assert.deepEqual(
			groups.map(({ kind, summary }) => `${kind}:${summary}`),
			[
				"exception:Bad state: a",
				"exception:Bad state: b",
				"overflow:A RenderFlex overflowed by # pixels on the right.",
			],
		);
	});
});
