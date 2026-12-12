import assert from "node:assert/strict";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, mock, test } from "node:test";
import { phoneDevices } from "../src/devices.ts";
import type { FindingsFile } from "../src/findings.ts";
import type { Manifest } from "../src/manifest.ts";
import { runReportCommand } from "../src/report-command.ts";
import { captureFileName } from "../src/route.ts";
import {
	evidenceFor,
	findingFor,
	manifestFixture,
	runFolderName,
	useCasePath,
} from "./report-fixtures.ts";

const technicalFingerprints = ["exception|Fehler A|a", "overflow|Fehler B|b"];
const flagFingerprint = `flag|identical-language|${useCasePath}`;

const knownDecisionsText =
	"| ID | Entscheidung | Quelle | Geltungsbereich |\n|---|---|---|---|\n| KD-54 | Feste englische Katalogtexte sind erlaubt | AGENTS.md | Foundations-Seiten |\n";

const boardExcerptText =
	"---\nstatus: board\nretrieved: 2026-12-11\nsource: board\nversion: 1796138359-1e1a\nimages: none\nreason: -\n---\n";

let directory: string;
let runFolder: string;
let findingsPath: string;
let knownDecisionsPath: string;
let boardExcerptPath: string;

function options(overrides: Partial<Record<string, string>> = {}) {
	return {
		run: runFolder,
		findings: findingsPath,
		knownDecisions: knownDecisionsPath,
		boardExcerpt: boardExcerptPath,
		...overrides,
	};
}

async function writeRunFolder(
	group: string | null,
	manifest: Manifest = manifestFixture(),
): Promise<void> {
	await mkdir(join(runFolder, "captures"), { recursive: true });
	const file = captureFileName({
		path: useCasePath,
		device: phoneDevices[0],
		theme: "Light",
		language: "de",
	});
	await writeFile(join(runFolder, "captures", file), "png");
	await writeFile(join(runFolder, "manifest.json"), JSON.stringify(manifest));
	await writeFile(
		join(runFolder, "flags.json"),
		JSON.stringify({ thresholds: {}, flags: [] }),
	);
	const technical = technicalFingerprints.map((fingerprint) =>
		findingFor({
			origin: "auto",
			fingerprint,
			category: "technical",
			severity: "blocker",
			title: `Technisch ${fingerprint}`,
			evidence: [evidenceFor({ screenshot: file })],
		}),
	);
	const flag = findingFor({
		origin: "auto",
		fingerprint: flagFingerprint,
		category: "use-case-quality",
		severity: "polish",
		title: "Deutsch und Englisch sehen gleich aus",
	});
	await writeFile(
		join(runFolder, "auto-findings.json"),
		JSON.stringify({
			run: runFolderName,
			group,
			findings: [...technical, flag],
		}),
	);
}

async function readFindings(): Promise<FindingsFile> {
	return JSON.parse(await readFile(findingsPath, "utf8")) as FindingsFile;
}

async function writeFindings(file: FindingsFile): Promise<void> {
	await writeFile(findingsPath, `${JSON.stringify(file, null, 2)}\n`);
}

beforeEach(async () => {
	directory = await mkdtemp(join(tmpdir(), "review-report-"));
	runFolder = join(directory, runFolderName);
	findingsPath = join(directory, "findings.json");
	knownDecisionsPath = join(directory, "known-decisions.md");
	boardExcerptPath = join(directory, "board-excerpt.md");
	await writeFile(knownDecisionsPath, knownDecisionsText);
	await writeFile(boardExcerptPath, boardExcerptText);
	await writeRunFolder("foundations");
	mock.method(console, "log", () => undefined);
	mock.method(console, "error", () => undefined);
});

afterEach(async () => {
	mock.restoreAll();
	await rm(directory, { recursive: true, force: true });
});

describe("runReportCommand", () => {
	test("a missing findings file is created with numbered technical findings, an unnumbered candidate and the report", async () => {
		const code = await runReportCommand(options());

		assert.equal(code, 0);
		const file = await readFindings();
		assert.deepEqual(
			file.findings.map(({ id, fingerprint }) => [id, fingerprint]),
			[
				["FOU-01", technicalFingerprints[0]],
				["FOU-02", technicalFingerprints[1]],
			],
		);
		assert.deepEqual(file.counters, { FOU: 2 });
		assert.deepEqual(
			file.candidates.map(({ id, fingerprint }) => [id, fingerprint]),
			[[undefined, flagFingerprint]],
		);
		const report = await readFile(join(runFolder, "report.html"), "utf8");
		assert.ok(report.includes("FOU-01"));
		assert.ok(
			report
				.split('<section id="candidates">')[1]
				.includes("Ungeprüfte automatische Befunde"),
		);
	});

	test("a second run with the same inputs leaves the findings file byte-identical", async () => {
		await runReportCommand(options());
		const first = await readFile(findingsPath, "utf8");

		const code = await runReportCommand(options());

		assert.equal(code, 0);
		assert.equal(await readFile(findingsPath, "utf8"), first);
	});

	test("a deleted finding never frees its number: the agent finding gets FOU-03 and the returning automatic one FOU-04", async () => {
		await runReportCommand(options());
		const file = await readFindings();
		await writeFindings({
			...file,
			findings: [file.findings[0], findingFor()],
		});

		await runReportCommand(options());

		const after = await readFindings();
		assert.deepEqual(
			after.findings.map(({ id, fingerprint }) => [id, fingerprint]),
			[
				["FOU-01", technicalFingerprints[0]],
				["FOU-03", undefined],
				["FOU-04", technicalFingerprints[1]],
			],
		);
		assert.deepEqual(after.counters, { FOU: 4 });
	});

	test("a candidate moved into the dismissals is neither numbered nor listed again and the counter stays", async () => {
		await runReportCommand(options());
		const file = await readFindings();
		await writeFindings({
			...file,
			candidates: [],
			dismissals: [{ fingerprint: flagFingerprint, reason: "sprachneutral" }],
		});

		const code = await runReportCommand(options());

		assert.equal(code, 0);
		const after = await readFindings();
		assert.deepEqual(after.candidates, []);
		assert.equal(after.findings.length, 2);
		assert.deepEqual(after.counters, { FOU: 2 });
		const report = await readFile(join(runFolder, "report.html"), "utf8");
		assert.ok(!report.includes("Ungeprüfte automatische Befunde"));
		assert.ok(report.includes("sprachneutral"));
	});

	test("a candidate moved into a known decision match is not listed again", async () => {
		await runReportCommand(options());
		const file = await readFindings();
		await writeFindings({
			...file,
			candidates: [],
			knownDecisionMatches: [
				{
					knownDecision: "KD-54",
					useCases: [useCasePath],
					note: "Beispielsatz",
					fingerprint: flagFingerprint,
				},
			],
		});

		await runReportCommand(options());

		const after = await readFindings();
		assert.deepEqual(after.candidates, []);
		const report = await readFile(join(runFolder, "report.html"), "utf8");
		assert.ok(report.includes("Feste englische Katalogtexte sind erlaubt"));
	});

	test("a findings file of another group is rejected with code 1 and stays unchanged", async () => {
		const other = { ...(await createdFile()), group: "lists", prefix: "LST" };
		await writeFile(findingsPath, JSON.stringify(other));
		const before = await readFile(findingsPath, "utf8");

		const code = await runReportCommand(options());

		assert.equal(code, 1);
		assert.equal(await readFile(findingsPath, "utf8"), before);
	});

	test("an unknown known decision ID is rejected with code 1 and the file stays unchanged", async () => {
		const file = await createdFile();
		await writeFindings({
			...file,
			knownDecisionMatches: [
				{ knownDecision: "KD-99", useCases: [useCasePath], note: "x" },
			],
		});
		const before = await readFile(findingsPath, "utf8");

		const code = await runReportCommand(options());

		assert.equal(code, 1);
		assert.equal(await readFile(findingsPath, "utf8"), before);
	});

	test("a findings file that is not JSON is rejected with code 1", async () => {
		await writeFile(findingsPath, "{ not json");

		const code = await runReportCommand(options());

		assert.equal(code, 1);
		assert.equal(await readFile(findingsPath, "utf8"), "{ not json");
	});

	test("a missing board excerpt gives code 2 and writes neither findings nor report", async () => {
		const code = await runReportCommand(
			options({ boardExcerpt: join(directory, "missing.md") }),
		);

		assert.equal(code, 2);
		await assert.rejects(readFile(findingsPath, "utf8"));
		await assert.rejects(readFile(join(runFolder, "report.html"), "utf8"));
	});

	test("an invalid run gives code 1, names its reasons and writes neither findings nor report", async () => {
		await writeRunFolder(
			"foundations",
			manifestFixture({
				valid: false,
				invalidReasons: ["canary not detected: overflow"],
			}),
		);
		const messages: string[] = [];
		mock.method(console, "error", (message: string) => messages.push(message));

		const code = await runReportCommand(options());

		assert.equal(code, 1);
		assert.ok(messages.join("\n").includes("canary not detected: overflow"));
		await assert.rejects(readFile(findingsPath, "utf8"));
		await assert.rejects(readFile(join(runFolder, "report.html"), "utf8"));
	});

	test("a run of mixed groups gives code 2", async () => {
		await writeRunFolder(null);

		const code = await runReportCommand(options());

		assert.equal(code, 2);
		await assert.rejects(readFile(findingsPath, "utf8"));
	});
});

async function createdFile(): Promise<FindingsFile> {
	await runReportCommand(options());
	return readFindings();
}
