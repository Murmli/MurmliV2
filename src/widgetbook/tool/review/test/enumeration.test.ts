import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { countGeneratedUseCases, parseUseCases } from "../src/enumeration.ts";

describe("parseUseCases", () => {
	test("a list of path and name objects returns the use cases", () => {
		const useCases = parseUseCases(
			JSON.stringify([
				{ path: "components/a/b", name: "Default" },
				{ path: "components/a/c", name: "Other" },
			]),
		);

		assert.deepEqual(useCases, [
			{ path: "components/a/b", name: "Default" },
			{ path: "components/a/c", name: "Other" },
		]);
	});

	test("an empty list throws", () => {
		assert.throws(() => parseUseCases("[]"));
	});

	test("an entry without a name throws", () => {
		assert.throws(() => parseUseCases(JSON.stringify([{ path: "a/b" }])));
	});

	test("an entry with a non-string path throws", () => {
		assert.throws(() =>
			parseUseCases(JSON.stringify([{ path: 1, name: "Default" }])),
		);
	});

	test("two entries with the same path throw", () => {
		assert.throws(() =>
			parseUseCases(
				JSON.stringify([
					{ path: "a/b", name: "One" },
					{ path: "a/b", name: "Two" },
				]),
			),
		);
	});
});

test("countGeneratedUseCases counts every WidgetbookUseCase( occurrence", () => {
	const source = [
		"WidgetbookUseCase(name: 'A', builder: a),",
		"WidgetbookComponent(name: 'B', useCases: [",
		"WidgetbookUseCase(name: 'C', builder: c),",
		"WidgetbookUseCase(name: 'D', builder: d),",
	].join("\n");

	assert.equal(countGeneratedUseCases(source), 3);
});
