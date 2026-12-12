import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { describeStandard, readStandard } from "../src/standard.ts";

function excerpt(values: Record<string, string | undefined>): string {
	const lines = Object.entries(values)
		.filter(([, value]) => value !== undefined)
		.map(([key, value]) => `${key}: ${value}`);
	return `---\n${lines.join("\n")}\n---\n\n# Board-Auszug\n`;
}

const boardValues = {
	status: "board",
	retrieved: "2026-12-11",
	source: "https://claude.ai/artifact/Q2v8xxQJDZGBZmrQWuAAmS",
	version: "1796138359-1e1a",
	images: "4",
	reason: "-",
};

describe("readStandard", () => {
	test("a board frontmatter gives a board standard with its source, version and images", () => {
		assert.deepEqual(readStandard(excerpt(boardValues)), {
			kind: "board",
			retrieved: "2026-12-11",
			source: "https://claude.ai/artifact/Q2v8xxQJDZGBZmrQWuAAmS",
			version: "1796138359-1e1a",
			images: "4",
		});
	});

	test("a board frontmatter with images none and a reason text is still a board standard", () => {
		const standard = readStandard(
			excerpt({ ...boardValues, images: "none", reason: "keine Bilder: ok" }),
		);
		assert.equal(standard.kind, "board");
	});

	test("a fallback frontmatter gives a fallback standard with its reason", () => {
		assert.deepEqual(
			readStandard(
				excerpt({
					...boardValues,
					status: "fallback",
					reason: "Board offline",
				}),
			),
			{ kind: "fallback", retrieved: "2026-12-11", reason: "Board offline" },
		);
	});

	test("a fallback without a reason throws", () => {
		assert.throws(
			() => readStandard(excerpt({ ...boardValues, status: "fallback" })),
			/needs a reason/,
		);
	});

	test("a missing retrieved key throws and names the key", () => {
		assert.throws(
			() => readStandard(excerpt({ ...boardValues, retrieved: undefined })),
			/no retrieved/,
		);
	});

	test("an unknown status throws", () => {
		assert.throws(
			() => readStandard(excerpt({ ...boardValues, status: "maybe" })),
			/"maybe" is neither board nor fallback/,
		);
	});

	test("a malformed retrieved date throws", () => {
		assert.throws(
			() => readStandard(excerpt({ ...boardValues, retrieved: "11.12.2026" })),
			/not YYYY-MM-DD/,
		);
	});

	test("a text without frontmatter throws", () => {
		assert.throws(() => readStandard("# Board-Auszug\n"), /no frontmatter/);
	});

	test("a frontmatter that is never closed throws", () => {
		assert.throws(
			() => readStandard("---\nstatus: board\n# Board-Auszug\n"),
			/no frontmatter/,
		);
	});
});

describe("describeStandard", () => {
	test("a board standard names the board, the date and the version", () => {
		assert.equal(
			describeStandard(readStandard(excerpt(boardValues))),
			"Maßstab: Board „Design-Basis“ (Auszug vom 2026-12-11, Version 1796138359-1e1a) und Material 3",
		);
	});

	test("a fallback standard names the token files, Material 3 and the reason", () => {
		assert.equal(
			describeStandard({
				kind: "fallback",
				retrieved: "2026-12-11",
				reason: "Board offline",
			}),
			"Maßstab: Token-Dateien (src/app/lib/app/ui_kit/foundations) und Material 3, weil das Board nicht lesbar war (Board offline)",
		);
	});
});
