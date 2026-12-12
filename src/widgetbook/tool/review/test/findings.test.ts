import assert from "node:assert/strict";
import { mkdtemp, readdir, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, test } from "node:test";
import {
	allocateIds,
	type Evidence,
	emptyFindingsFile,
	type Finding,
	type FindingsFile,
	mergeAutoFindings,
	readFindingsFile,
	validateFindingsFile,
	writeFindingsFile,
} from "../src/findings.ts";

const knownDecisionIds = new Set(["KD-01", "KD-02"]);

function evidence(screenshot = "one.png", run = "run-1"): Evidence {
	return {
		useCase: "foundations/tokens/appcolors/primary",
		device: "iPhone 13",
		theme: "Light",
		language: "de",
		screenshot,
		run,
	};
}

function finding(overrides: Partial<Finding> = {}): Finding {
	return {
		origin: "agent",
		category: "design-basis",
		severity: "should",
		title: "Radius weicht vom Board ab",
		standard: { source: "Board", reference: "Radien" },
		evidence: [evidence()],
		recommendation: "Radius auf 16 setzen",
		...overrides,
	};
}

function automatic(fingerprint: string, overrides: Partial<Finding> = {}) {
	return finding({ origin: "auto", fingerprint, ...overrides });
}

function fileWith(overrides: Partial<FindingsFile> = {}): FindingsFile {
	return { ...emptyFindingsFile("foundations"), ...overrides };
}

function problemsOf(value: unknown): string[] {
	return validateFindingsFile(value, knownDecisionIds).problems;
}

describe("allocateIds", () => {
	test("two findings without ID after counter 7 get FOU-08 and FOU-09", () => {
		const result = allocateIds(
			fileWith({
				counters: { FOU: 7 },
				findings: [finding(), finding({ title: "Zweiter Fund" })],
			}),
		);
		assert.deepEqual(
			result.findings.map(({ id }) => id),
			["FOU-08", "FOU-09"],
		);
		assert.deepEqual(result.counters, { FOU: 9 });
	});

	test("a file at counter 99 gives FOU-100 next", () => {
		const result = allocateIds(
			fileWith({ counters: { FOU: 99 }, findings: [finding()] }),
		);
		assert.equal(result.findings[0].id, "FOU-100");
	});

	test("a deleted finding never frees its ID", () => {
		const allocated = allocateIds(
			fileWith({ findings: [finding(), finding({ title: "Zweiter Fund" })] }),
		);
		const afterDeletion = {
			...allocated,
			findings: [allocated.findings[0]],
		};
		const result = allocateIds({
			...afterDeletion,
			findings: [...afterDeletion.findings, finding({ title: "Neuer Fund" })],
		});
		assert.deepEqual(
			result.findings.map(({ id }) => id),
			["FOU-01", "FOU-03"],
		);
	});

	test("a candidate stays without ID while the finding next to it is numbered", () => {
		const result = allocateIds(
			fileWith({
				findings: [finding()],
				candidates: [automatic("flag|empty|a")],
			}),
		);
		assert.equal(result.findings[0].id, "FOU-01");
		assert.equal(result.candidates[0].id, undefined);
		assert.deepEqual(result.counters, { FOU: 1 });
	});

	test("an existing ID stays unchanged", () => {
		const result = allocateIds(
			fileWith({
				counters: { FOU: 3 },
				findings: [finding({ id: "FOU-03" }), finding()],
			}),
		);
		assert.deepEqual(
			result.findings.map(({ id }) => id),
			["FOU-03", "FOU-04"],
		);
	});
});

describe("validateFindingsFile", () => {
	test("a numbered file with candidates, matches and dismissals is valid", () => {
		const file = fileWith({
			counters: { FOU: 1 },
			findings: [finding({ id: "FOU-01" })],
			candidates: [automatic("flag|empty|a")],
			knownDecisionMatches: [
				{
					knownDecision: "KD-01",
					useCases: ["a"],
					note: "Titel",
					fingerprint: "flag|edge|a",
				},
			],
			dismissals: [{ fingerprint: "flag|monochrome|a", reason: "neutral" }],
		});
		assert.deepEqual(validateFindingsFile(file, knownDecisionIds), {
			file,
			problems: [],
		});
	});

	test("a finding without category reports the category", () => {
		const { category: _removed, ...incomplete } = finding();
		assert.match(
			problemsOf(fileWith({ findings: [incomplete as Finding] })).join("\n"),
			/findings\[0\]: category "undefined" is invalid/,
		);
	});

	test("an unknown severity is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					findings: [finding({ severity: "critical" as Finding["severity"] })],
				}),
			).join("\n"),
			/severity "critical" is invalid/,
		);
	});

	test("an empty evidence list is reported", () => {
		assert.match(
			problemsOf(fileWith({ findings: [finding({ evidence: [] })] })).join(
				"\n",
			),
			/evidence needs at least one entry/,
		);
	});

	test("an evidence entry without theme is reported", () => {
		const { theme: _removed, ...withoutTheme } = evidence();
		assert.match(
			problemsOf(
				fileWith({
					findings: [finding({ evidence: [withoutTheme as Evidence] })],
				}),
			).join("\n"),
			/findings\[0\]\.evidence\[0\]: theme is missing/,
		);
	});

	test("an empty recommendation is reported", () => {
		assert.match(
			problemsOf(
				fileWith({ findings: [finding({ recommendation: " " })] }),
			).join("\n"),
			/recommendation is missing/,
		);
	});

	test("a missing standard source is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					findings: [finding({ standard: { source: "", reference: "x" } })],
				}),
			).join("\n"),
			/standard: source is missing/,
		);
	});

	test("a technical finding with severity should is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					findings: [finding({ category: "technical", severity: "should" })],
				}),
			).join("\n"),
			/technical finding must have severity blocker/,
		);
	});

	test("an ID above the counter is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					counters: { FOU: 1 },
					findings: [finding({ id: "FOU-02" })],
				}),
			).join("\n"),
			/"FOU-02" is above counters\.FOU \(1\)/,
		);
	});

	test("a duplicated ID is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					counters: { FOU: 1 },
					findings: [finding({ id: "FOU-01" }), finding({ id: "FOU-01" })],
				}),
			).join("\n"),
			/"FOU-01" is used twice/,
		);
	});

	test("an ID with another prefix is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					counters: { FOU: 1 },
					findings: [finding({ id: "ATO-01" })],
				}),
			).join("\n"),
			/does not have the form FOU-NN/,
		);
	});

	test("an auto finding without fingerprint is reported", () => {
		assert.match(
			problemsOf(fileWith({ findings: [finding({ origin: "auto" })] })).join(
				"\n",
			),
			/findings\[0\]: fingerprint is missing/,
		);
	});

	test("a known decision match naming an unknown KD ID is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					knownDecisionMatches: [
						{ knownDecision: "KD-99", useCases: ["a"], note: "x" },
					],
				}),
			).join("\n"),
			/unknown known decision "KD-99"/,
		);
	});

	test("a dismissal whose fingerprint is also a finding is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					findings: [
						automatic("flag|empty|a", {
							category: "technical",
							severity: "blocker",
						}),
					],
					dismissals: [{ fingerprint: "flag|empty|a", reason: "neutral" }],
				}),
			).join("\n"),
			/dismissals\[0\]: fingerprint "flag\|empty\|a" is already used by findings\[0\]/,
		);
	});

	test("a candidate with an ID is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					counters: { FOU: 1 },
					candidates: [automatic("flag|empty|a", { id: "FOU-01" })],
				}),
			).join("\n"),
			/candidates\[0\]: a candidate must not have an id/,
		);
	});

	test("a candidate without fingerprint is reported", () => {
		assert.match(
			problemsOf(fileWith({ candidates: [finding({ origin: "auto" })] })).join(
				"\n",
			),
			/candidates\[0\]: fingerprint is missing/,
		);
	});

	test("a fingerprint in candidates and dismissals is reported", () => {
		assert.match(
			problemsOf(
				fileWith({
					candidates: [automatic("flag|empty|a")],
					dismissals: [{ fingerprint: "flag|empty|a", reason: "neutral" }],
				}),
			).join("\n"),
			/already used by candidates\[0\]/,
		);
	});

	test("all problems of a file are collected, not only the first", () => {
		const problems = problemsOf(
			fileWith({
				findings: [
					finding({ evidence: [], recommendation: "" }),
					finding({ title: "" }),
				],
			}),
		);
		assert.equal(problems.length, 3);
	});

	test("a prefix that does not belong to the group is reported", () => {
		assert.match(
			problemsOf({ ...fileWith(), prefix: "ATO" }).join("\n"),
			/prefix must be FOU for group foundations/,
		);
	});
});

describe("mergeAutoFindings", () => {
	const technical = (fingerprint: string, screenshot: string) =>
		automatic(fingerprint, {
			category: "technical",
			severity: "blocker",
			evidence: [evidence(screenshot, "run-2")],
		});

	test("an existing finding keeps its ID and gets the evidence of the newest run", () => {
		const file = fileWith({
			counters: { FOU: 3 },
			findings: [
				automatic("overflow|a|b", {
					id: "FOU-03",
					category: "technical",
					severity: "blocker",
					title: "Alter Titel",
				}),
			],
		});
		const result = mergeAutoFindings(file, [
			{ ...technical("overflow|a|b", "newer.png"), title: "Neuer Titel" },
		]);
		assert.equal(result.findings.length, 1);
		assert.equal(result.findings[0].id, "FOU-03");
		assert.equal(result.findings[0].title, "Alter Titel");
		assert.deepEqual(result.findings[0].evidence, [
			evidence("newer.png", "run-2"),
		]);
	});

	test("a new technical fingerprint is appended to findings without ID", () => {
		const result = mergeAutoFindings(fileWith(), [
			technical("exception|a|b", "x.png"),
		]);
		assert.equal(result.findings.length, 1);
		assert.equal(result.findings[0].id, undefined);
		assert.equal(result.candidates.length, 0);
	});

	test("a new flag fingerprint is appended to candidates", () => {
		const result = mergeAutoFindings(fileWith(), [
			automatic("flag|empty|a", { category: "use-case-quality" }),
		]);
		assert.equal(result.findings.length, 0);
		assert.equal(result.candidates.length, 1);
	});

	test("an existing candidate gets the evidence of the newest run", () => {
		const file = fileWith({
			candidates: [automatic("flag|empty|a", { category: "use-case-quality" })],
		});
		const result = mergeAutoFindings(file, [
			automatic("flag|empty|a", {
				category: "use-case-quality",
				evidence: [evidence("newer.png", "run-2")],
			}),
		]);
		assert.equal(result.candidates.length, 1);
		assert.deepEqual(result.candidates[0].evidence, [
			evidence("newer.png", "run-2"),
		]);
	});

	test("fingerprints of known decision matches and dismissals are skipped", () => {
		const file = fileWith({
			knownDecisionMatches: [
				{
					knownDecision: "KD-01",
					useCases: ["a"],
					note: "x",
					fingerprint: "flag|edge|a",
				},
			],
			dismissals: [{ fingerprint: "flag|empty|a", reason: "neutral" }],
		});
		const result = mergeAutoFindings(file, [
			automatic("flag|edge|a", { category: "use-case-quality" }),
			automatic("flag|empty|a", { category: "use-case-quality" }),
		]);
		assert.deepEqual(result, file);
	});

	test("a finding written by the agent is never touched", () => {
		const file = fileWith({
			counters: { FOU: 1 },
			findings: [finding({ id: "FOU-01", fingerprint: "flag|empty|a" })],
		});
		const result = mergeAutoFindings(file, [
			automatic("flag|empty|a", {
				category: "use-case-quality",
				evidence: [evidence("newer.png", "run-2")],
			}),
		]);
		assert.deepEqual(result, file);
	});

	test("merging the same automatic findings twice changes nothing", () => {
		const automaticFindings = [
			technical("exception|a|b", "x.png"),
			automatic("flag|empty|a", { category: "use-case-quality" }),
		];
		const once = mergeAutoFindings(fileWith(), automaticFindings);
		assert.deepEqual(mergeAutoFindings(once, automaticFindings), once);
	});

	test("an automatic finding dismissed after the merge is not added again", () => {
		const automaticFinding = automatic("flag|empty|a", {
			category: "use-case-quality",
		});
		const merged = mergeAutoFindings(fileWith(), [automaticFinding]);
		const dismissed: FindingsFile = {
			...merged,
			candidates: [],
			dismissals: [{ fingerprint: "flag|empty|a", reason: "neutral" }],
		};
		assert.deepEqual(
			mergeAutoFindings(dismissed, [automaticFinding]),
			dismissed,
		);
	});

	test("an automatic finding without fingerprint is rejected", () => {
		assert.throws(
			() => mergeAutoFindings(fileWith(), [finding({ origin: "auto" })]),
			/needs a fingerprint/,
		);
	});
});

describe("writeFindingsFile", () => {
	test("a written file reads back unchanged and leaves no temporary file", async () => {
		const directory = await mkdtemp(join(tmpdir(), "findings-"));
		try {
			const path = join(directory, "FINDINGS.json");
			const file = allocateIds(fileWith({ findings: [finding()] }));
			await writeFindingsFile(path, file);
			await writeFindingsFile(path, file);
			assert.deepEqual(await readFindingsFile(path), file);
			assert.deepEqual(await readdir(directory), ["FINDINGS.json"]);
		} finally {
			await rm(directory, { recursive: true, force: true });
		}
	});
});
