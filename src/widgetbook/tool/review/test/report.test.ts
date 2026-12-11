import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { emptyFindingsFile, type FindingsFile } from "../src/findings.ts";
import { type ReportData, renderReport } from "../src/report.ts";
import {
	capturesFor,
	evidenceFor,
	findingFor,
	manifestFixture,
	runFolderName,
	useCasePath,
} from "./report-fixtures.ts";

const otherUseCasePath = "foundations/tokens/appcolors/primary";

const knownDecisions = [
	{
		id: "KD-54",
		decision: "Feste englische Katalogtexte sind erlaubt",
		source: "AGENTS.md Abschnitt App",
		scope: "Foundations-Seiten",
	},
];

const standard = {
	kind: "board",
	retrieved: "2026-12-11",
	source: "board",
	version: "1796138359-1e1a",
	images: "none",
} as const;

function sheetData(overrides: Partial<ReportData> = {}): ReportData {
	return {
		runFolderName,
		manifest: manifestFixture(),
		useCases: [
			{ path: useCasePath, name: "Text styles" },
			{ path: otherUseCasePath, name: "Primary" },
		],
		captures: capturesFor([useCasePath, otherUseCasePath], [0, 1]),
		autoFindings: [],
		...overrides,
	};
}

function withContext(
	file: Partial<FindingsFile>,
	overrides: Partial<ReportData> = {},
): ReportData {
	return sheetData({
		findingsContext: {
			file: { ...emptyFindingsFile("foundations"), ...file },
			knownDecisions,
			standard,
		},
		...overrides,
	});
}

function imageTags(html: string): string[] {
	return html.match(/<img [^>]*>/g) ?? [];
}

describe("renderReport contact sheets", () => {
	test("two use cases on two devices give four sheets of four lazy images each", () => {
		const html = renderReport(sheetData());

		assert.equal(html.match(/<table class="sheet">/g)?.length, 4);
		assert.equal(imageTags(html).length, 16);
		assert.ok(imageTags(html).every((tag) => tag.includes('loading="lazy"')));
	});

	test("the images of a sheet follow the order Hell de, Hell en, Dunkel de, Dunkel en", () => {
		const html = renderReport(sheetData());

		const firstSheet = html.split('<table class="sheet">')[1];
		const sources = [...firstSheet.matchAll(/<img [^>]*src="([^"]+)"/g)]
			.slice(0, 4)
			.map(([, source]) => source);
		assert.deepEqual(
			sources.map(
				(source) => source.match(/--(Light|Dark)-(de|en)\.png$/)?.[0],
			),
			["--Light-de.png", "--Light-en.png", "--Dark-de.png", "--Dark-en.png"],
		);
	});

	test("an unstable capture carries the badge instabil and a stable one does not", () => {
		const captures = capturesFor([useCasePath], [0]);
		captures[0] = { ...captures[0], unstable: true };

		const html = renderReport(sheetData({ captures }));

		assert.equal(html.match(/>instabil</g)?.length, 1);
	});

	test("a flagged capture carries its flag kind and the use case lists it", () => {
		const captures = capturesFor([useCasePath], [0]);
		captures[1] = { ...captures[1], flags: ["edge"] };

		const html = renderReport(sheetData({ captures }));

		assert.ok(html.includes('<span class="badge flag">edge</span>'));
		assert.ok(html.includes("Auffälligkeiten: edge"));
	});

	test("a missing capture renders fehlt instead of an image", () => {
		const captures = capturesFor([useCasePath], [0]).slice(1);

		const html = renderReport(sheetData({ captures }));

		assert.equal(html.match(/<td>fehlt<\/td>/g)?.length, 1);
	});

	test("the header names run, local changes, devices with DPR, counts and validity", () => {
		const html = renderReport(
			sheetData({
				manifest: manifestFixture({
					git: { sha: "ab12cd3", dirty: true },
					valid: false,
					invalidReasons: ["canary not detected: async"],
				}),
			}),
		);

		assert.ok(html.includes("ab12cd3 mit lokalen Änderungen"));
		assert.ok(html.includes("iPhone 13 (Fenster 390×844, DPR 2)"));
		assert.ok(html.includes("1 von 1 Use Cases, 4 von 4 Aufnahmen"));
		assert.ok(html.includes("ungültig:\ncanary not detected: async"));
		assert.ok(html.includes("Overflow ja, Ausnahme ja, Async ja"));
	});
});

describe("renderReport findings", () => {
	test("without a findings context the automatic findings have no ID and the report command is named", () => {
		const html = renderReport(
			sheetData({
				autoFindings: [
					findingFor({
						origin: "auto",
						fingerprint: "flag|edge|x",
						title: "Inhalt am Rand abgeschnitten",
					}),
				],
			}),
		);

		assert.ok(html.includes("ohne ID"));
		assert.ok(html.includes("npm run report"));
		assert.ok(html.includes("Maßstab: nicht angegeben"));
		assert.ok(!html.includes("vorläufig"));
	});

	test("findings are listed by severity and then by ID with category and standard", () => {
		const html = renderReport(
			withContext({
				counters: { FOU: 11 },
				findings: [
					findingFor({ id: "FOU-10", severity: "polish" }),
					findingFor({ id: "FOU-02", severity: "should" }),
					findingFor({
						id: "FOU-09",
						severity: "blocker",
						category: "technical",
					}),
					findingFor({ id: "FOU-03", severity: "should" }),
				],
			}),
		);

		const positions = ["FOU-09", "FOU-02", "FOU-03", "FOU-10"].map((id) =>
			html.indexOf(`<h3>${id} `),
		);
		assert.ok(positions.every((position) => position > 0));
		assert.deepEqual(
			positions,
			positions.toSorted((left, right) => left - right),
		);
		assert.ok(html.includes("Technischer Fehler"));
		assert.ok(html.includes("Maßstab: Board Design-Basis, Radien"));
		assert.ok(html.includes("Empfehlung: Radius auf 16 setzen"));
	});

	test("the header carries the standard sentence of the findings context", () => {
		const html = renderReport(withContext({}));

		assert.ok(
			html.includes(
				"Maßstab: Board „Design-Basis“ (Auszug vom 2026-12-11, Version 1796138359-1e1a) und Material 3",
			),
		);
	});

	test("an evidence thumbnail is labeled with device, theme and language and links the capture", () => {
		const html = renderReport(
			withContext({
				counters: { FOU: 1 },
				findings: [
					findingFor({
						id: "FOU-01",
						evidence: [evidenceFor({ theme: "Dark" })],
					}),
				],
			}),
		);

		assert.ok(html.includes("iPhone 13 · Dunkel · de"));
		assert.ok(
			html.includes(
				`<a href="captures/foundations__tokens__apptypography__text-styles--iphone-13--Light-de.png">`,
			),
		);
	});

	test("known decisions are listed with ID, decision, source, scope, use cases and note", () => {
		const html = renderReport(
			withContext({
				knownDecisionMatches: [
					{
						knownDecision: "KD-54",
						useCases: [useCasePath],
						note: "Beispielsatz bewusst englisch",
						fingerprint: "flag|identical-language|x",
					},
				],
			}),
		);

		const section = html.split('<section id="known-decisions">')[1];
		for (const text of [
			"KD-54",
			"Feste englische Katalogtexte sind erlaubt",
			"AGENTS.md Abschnitt App",
			"Foundations-Seiten",
			useCasePath,
			"Beispielsatz bewusst englisch",
		]) {
			assert.ok(section.includes(text), text);
		}
	});

	test("a dismissal appears with its reason in its own section and not as a finding", () => {
		const html = renderReport(
			withContext({
				dismissals: [
					{
						fingerprint: "flag|identical-language|y",
						reason: "sprachneutral, zeigt keinen Text",
					},
				],
			}),
		);

		const section = html.split('<section id="dismissals">')[1];
		assert.ok(section.includes("sprachneutral, zeigt keinen Text"));
		assert.ok(html.includes("<h2>Befunde (0)</h2>"));
	});

	test("two candidates are listed without ID and the header says vorläufig with the count", () => {
		const candidate = (fingerprint: string) =>
			findingFor({
				origin: "auto",
				fingerprint,
				category: "use-case-quality",
			});
		const html = renderReport(
			withContext({
				candidates: [candidate("flag|edge|a"), candidate("flag|edge|b")],
			}),
		);

		assert.ok(
			html.includes(
				"vorläufig: 2 automatische Befunde noch nicht gegen die bekannten Entscheidungen geprüft",
			),
		);
		const section = html.split('<section id="candidates">')[1];
		assert.ok(section.includes("Ungeprüfte automatische Befunde (2)"));
		assert.equal(section.match(/ohne ID/g)?.length, 2);
		assert.ok(section.includes("flag|edge|a"));
	});

	test("without candidates neither the section nor the vorläufig line appears", () => {
		const html = renderReport(withContext({}));

		assert.ok(!html.includes("Ungeprüfte automatische Befunde"));
		assert.ok(!html.includes("vorläufig"));
	});

	test("a finding with evidence only from an older run is listed under Nicht im aktuellen Lauf gesehen", () => {
		const oldRun = "2026-12-01T08-00-00Z-0123abc";
		const html = renderReport(
			withContext({
				counters: { FOU: 2 },
				findings: [
					findingFor({ id: "FOU-01" }),
					findingFor({
						id: "FOU-02",
						evidence: [evidenceFor({ run: oldRun })],
					}),
				],
			}),
		);

		const [current, notSeen] = html.split('<section id="not-seen">');
		assert.ok(current.includes("<h3>FOU-01 "));
		assert.ok(!current.includes("<h3>FOU-02 "));
		assert.ok(notSeen.includes("<h3>FOU-02 "));
		assert.ok(notSeen.includes(`href="../${oldRun}/captures/`));
	});
});

describe("renderReport escaping", () => {
	test("a finding title with an image payload appears escaped", () => {
		const html = renderReport(
			withContext({
				counters: { FOU: 1 },
				findings: [
					findingFor({
						id: "FOU-01",
						title: "<img src=x onerror=alert(1)>",
					}),
				],
			}),
		);

		assert.ok(html.includes("&lt;img src=x onerror=alert(1)&gt;"));
		assert.ok(!html.includes("<img src=x"));
	});

	test("an evidence entry with an unsafe file name is rendered as text without link", () => {
		const html = renderReport(
			withContext({
				counters: { FOU: 1 },
				findings: [
					findingFor({
						id: "FOU-01",
						evidence: [evidenceFor({ screenshot: "../../secret.png" })],
					}),
				],
			}),
		);

		assert.ok(html.includes("../../secret.png"));
		assert.ok(!html.includes('href="captures/..'));
		assert.ok(!html.includes('src="../../secret.png"'));
	});

	test("payloads in known decisions, dismissals and invalid reasons are escaped and no script or external resource remains", () => {
		const payload = '<script>alert("x")</script>';
		const html = renderReport(
			withContext(
				{
					knownDecisionMatches: [
						{ knownDecision: "KD-54", useCases: [payload], note: payload },
					],
					dismissals: [{ fingerprint: payload, reason: payload }],
				},
				{
					manifest: manifestFixture({
						valid: false,
						invalidReasons: [payload],
					}),
				},
			),
		);

		assert.ok(!html.includes("<script"));
		assert.ok(!/https?:\/\//.test(html));
		assert.ok(
			html.includes("&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;"),
		);
	});
});
