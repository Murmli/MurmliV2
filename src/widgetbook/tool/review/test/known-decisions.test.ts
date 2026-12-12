import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { readKnownDecisions } from "../src/known-decisions.ts";

const header =
	"| ID | Entscheidung | Quelle | Geltungsbereich |\n|----|---|---|---|";

describe("readKnownDecisions", () => {
	test("a plain row and a struck-through row are both returned with their four cells", () => {
		const decisions = readKnownDecisions(
			[
				"Regeln:",
				header,
				"| KD-01 | Titel von Dialogen und Sheets stehen in 22/28 | #212 Punkt 1 | Dialoge und Sheets |",
				"| KD-02 | ~~Alt~~ entfällt (2026-12-20, ersetzt) | AGENTS.md | alle Use Cases |",
			].join("\n"),
		);
		assert.deepEqual(decisions, [
			{
				id: "KD-01",
				decision: "Titel von Dialogen und Sheets stehen in 22/28",
				source: "#212 Punkt 1",
				scope: "Dialoge und Sheets",
			},
			{
				id: "KD-02",
				decision: "~~Alt~~ entfällt (2026-12-20, ersetzt)",
				source: "AGENTS.md",
				scope: "alle Use Cases",
			},
		]);
	});

	test("rows with Windows line endings and a three digit ID are read", () => {
		const decisions = readKnownDecisions(
			`${header}\r\n| KD-100 | Text | Quelle | Bereich |\r\n`,
		);
		assert.deepEqual(
			decisions.map(({ id }) => id),
			["KD-100"],
		);
	});

	test("a duplicated ID throws and names the ID", () => {
		assert.throws(
			() => readKnownDecisions("| KD-01 | A | B | C |\n| KD-01 | D | E | F |"),
			/KD-01 more than once/,
		);
	});

	test("a text without rows throws", () => {
		assert.throws(() => readKnownDecisions(header), /no KD rows/);
	});

	test("a row with a missing cell is not a decision", () => {
		assert.throws(() => readKnownDecisions("| KD-01 | A | B |"), /no KD rows/);
	});
});
