import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, test } from "node:test";
import { parseArguments } from "../src/arguments.ts";
import { parseUseCases } from "../src/enumeration.ts";
import {
	groupOf,
	groups,
	selectUseCases,
	unassignedPaths,
} from "../src/groups.ts";

const useCases = parseUseCases(
	readFileSync(new URL("fixtures/use-cases.json", import.meta.url), "utf8"),
);

describe("groups", () => {
	test("the 164 enumerated use cases split into 20, 35, 18, 36 and 55 per group", () => {
		const counts = Object.fromEntries(
			groups.map((group) => [
				group.name,
				selectUseCases(useCases, { group: group.name }).length,
			]),
		);

		assert.equal(useCases.length, 164);
		assert.deepEqual(counts, {
			foundations: 20,
			atoms: 35,
			lists: 18,
			navigation: 36,
			shopping: 55,
		});
	});

	test("every enumerated use case belongs to a group", () => {
		assert.deepEqual(unassignedPaths(useCases), []);
	});

	test("a component outside lists and navigation belongs to atoms", () => {
		assert.equal(groupOf("components/newbadge/default"), "atoms");
	});

	test("a path outside every group is listed as unassigned", () => {
		assert.deepEqual(
			unassignedPaths([
				{ path: "components/lists/default", name: "Default" },
				{ path: "experiments/sample/default", name: "Default" },
			]),
			["experiments/sample/default"],
		);
	});
});

describe("selectUseCases", () => {
	test("a path prefix returns only the paths starting with it", () => {
		const selected = selectUseCases(useCases, {
			pathPrefix: "components/dialogs/",
		});

		assert.equal(selected.length, 21);
		assert.ok(
			selected.every((useCase) =>
				useCase.path.startsWith("components/dialogs/"),
			),
		);
	});

	test("the lists group returns the 18 list, section and tile paths", () => {
		const selected = selectUseCases(useCases, { group: "lists" });

		assert.equal(selected.length, 18);
		assert.ok(selected.every((useCase) => groupOf(useCase.path) === "lists"));
	});

	test("the full selection returns all use cases", () => {
		assert.equal(selectUseCases(useCases, { all: true }).length, 164);
	});
});

describe("parseArguments", () => {
	test("run without an option selects all use cases", () => {
		assert.deepEqual(parseArguments(["run"]), {
			command: "run",
			selection: { all: true },
			workers: 3,
		});
	});

	test("a group name selects that group", () => {
		assert.deepEqual(parseArguments(["run", "--group", "shopping"]), {
			command: "run",
			selection: { group: "shopping" },
			workers: 3,
		});
	});

	test("a path prefix selects that prefix", () => {
		assert.deepEqual(
			parseArguments(["run", "--path-prefix", "components/dialogs/"]),
			{
				command: "run",
				selection: { pathPrefix: "components/dialogs/" },
				workers: 3,
			},
		);
	});

	test("an unknown group name is a usage error", () => {
		assert.ok("error" in parseArguments(["run", "--group", "colors"]));
	});

	test("a group together with a path prefix is a usage error", () => {
		assert.ok(
			"error" in
				parseArguments([
					"run",
					"--group",
					"lists",
					"--path-prefix",
					"components/",
				]),
		);
	});

	test("a path prefix with a leading slash is a usage error", () => {
		assert.ok(
			"error" in parseArguments(["run", "--path-prefix", "/components"]),
		);
	});

	test("an empty path prefix is a usage error", () => {
		assert.ok("error" in parseArguments(["run", "--path-prefix", ""]));
	});

	test("a worker count from 1 to 6 is accepted", () => {
		for (const workers of [1, 6]) {
			assert.deepEqual(parseArguments(["run", "--workers", String(workers)]), {
				command: "run",
				selection: { all: true },
				workers,
			});
		}
	});

	test("a worker count outside 1 to 6 or not an integer is a usage error", () => {
		for (const workers of ["0", "7", "-1", "2.5", "three", ""]) {
			assert.ok(
				"error" in parseArguments(["run", "--workers", workers]),
				workers,
			);
		}
	});
});
