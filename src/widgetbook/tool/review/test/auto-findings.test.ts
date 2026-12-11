import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { deriveAutoFindings, singleGroupOf } from "../src/auto-findings.ts";
import type { ErrorGroup } from "../src/errors.ts";
import {
	allocateIds,
	emptyFindingsFile,
	validateFindingsFile,
} from "../src/findings.ts";
import type { Flag } from "../src/flags.ts";

const runId = "2026-12-11T10-00-00Z-abcdef0";

const overflowGroup: ErrorGroup = {
	fingerprint:
		"overflow|A RenderFlex overflowed by # pixels on the right.|package:app/a.dart:#:#",
	kind: "overflow",
	summary: "A RenderFlex overflowed by # pixels on the right.",
	source: "package:app/a.dart:12:3",
	occurrences: [
		{
			useCase: "components/lists/entry",
			device: "iPhone 13",
			theme: "Light",
			language: "de",
			capture: "components__lists__entry--iphone-13--Light-de.png",
		},
		{
			useCase: "components/lists/entry",
			device: "iPhone SE",
			theme: "Dark",
			language: "en",
			capture: "components__lists__entry--iphone-se--Dark-en.png",
		},
	],
};

function languageFlag(device: string, slug: string): Flag {
	return {
		kind: "identical-language",
		useCase: "foundations/tokens/appcolors/primary",
		device,
		theme: "Light",
		files: [
			`foundations__tokens__appcolors__primary--${slug}--Light-de.png`,
			`foundations__tokens__appcolors__primary--${slug}--Light-en.png`,
		],
		detail: "identical across languages",
	};
}

function finalized(findings: ReturnType<typeof deriveAutoFindings>) {
	return validateFindingsFile(
		allocateIds({
			...emptyFindingsFile("foundations"),
			findings,
			prefix: "FOU",
		}),
		new Set(),
	);
}

describe("deriveAutoFindings", () => {
	test("an error group with two occurrences becomes one technical blocker with both states as evidence", () => {
		const [finding, ...rest] = deriveAutoFindings([overflowGroup], [], runId);
		assert.equal(rest.length, 0);
		assert.equal(finding.origin, "auto");
		assert.equal(finding.fingerprint, overflowGroup.fingerprint);
		assert.equal(finding.category, "technical");
		assert.equal(finding.severity, "blocker");
		assert.equal(
			finding.title,
			"Überlauf: A RenderFlex overflowed by # pixels on the right.",
		);
		assert.equal(finding.standard.source, "Werkzeug");
		assert.equal(finding.id, undefined);
		assert.deepEqual(finding.evidence[1], {
			useCase: "components/lists/entry",
			device: "iPhone SE",
			theme: "Dark",
			language: "en",
			screenshot: "components__lists__entry--iphone-se--Dark-en.png",
			run: runId,
		});
		assert.equal(finding.evidence.length, 2);
	});

	test("an error group without source names the report and the use case in the recommendation", () => {
		const { source: _removed, ...withoutSource } = overflowGroup;
		const [finding] = deriveAutoFindings([withoutSource], [], runId);
		assert.equal(
			finding.recommendation,
			"Ursache laut Fehlerbericht beheben (Bericht in errors.json, Use Case components/lists/entry)",
		);
	});

	test("each error kind gets its German title label", () => {
		const labels = (["exception", "page-error", "request-failed"] as const).map(
			(kind) =>
				deriveAutoFindings(
					[{ ...overflowGroup, kind }],
					[],
					runId,
				)[0].title.split(":")[0],
		);
		assert.deepEqual(labels, [
			"Ausnahme",
			"Seitenfehler",
			"Fehlgeschlagene Anfrage",
		]);
	});

	test("an identical-language flag on two devices becomes one polish finding with four evidence entries", () => {
		const [finding, ...rest] = deriveAutoFindings(
			[],
			[
				languageFlag("iPhone 13", "iphone-13"),
				languageFlag("iPhone SE", "iphone-se"),
			],
			runId,
		);
		assert.equal(rest.length, 0);
		assert.equal(
			finding.fingerprint,
			"flag|identical-language|foundations/tokens/appcolors/primary",
		);
		assert.equal(finding.category, "use-case-quality");
		assert.equal(finding.severity, "polish");
		assert.deepEqual(
			finding.evidence.map(({ device, theme, language }) => [
				device,
				theme,
				language,
			]),
			[
				["iPhone 13", "Light", "de"],
				["iPhone 13", "Light", "en"],
				["iPhone SE", "Light", "de"],
				["iPhone SE", "Light", "en"],
			],
		);
	});

	test("an identical-theme flag names Light and Dark in its evidence", () => {
		const [finding] = deriveAutoFindings(
			[],
			[
				{
					kind: "identical-theme",
					useCase: "a/b",
					device: "iPhone 13",
					language: "de",
					files: ["light.png", "dark.png"],
					detail: "identical across themes",
				},
			],
			runId,
		);
		assert.deepEqual(
			finding.evidence.map(({ theme, language, screenshot }) => [
				theme,
				language,
				screenshot,
			]),
			[
				["Light", "de", "light.png"],
				["Dark", "de", "dark.png"],
			],
		);
	});

	test("empty, monochrome and edge flags become one should finding per kind and use case", () => {
		const single = (kind: Flag["kind"], useCase: string): Flag => ({
			kind,
			useCase,
			device: "iPhone 13",
			theme: "Light",
			language: "de",
			files: [`${useCase}-${kind}.png`],
			detail: "x",
		});
		const findings = deriveAutoFindings(
			[],
			[
				single("edge", "a/b"),
				{ ...single("edge", "a/b"), device: "iPhone SE" },
				single("monochrome", "a/b"),
				single("empty", "a/c"),
			],
			runId,
		);
		assert.deepEqual(
			findings.map(({ fingerprint, severity }) => [fingerprint, severity]),
			[
				["flag|empty|a/c", "should"],
				["flag|monochrome|a/b", "should"],
				["flag|edge|a/b", "should"],
			],
		);
		assert.equal(findings[2].evidence.length, 2);
	});

	test("every derived finding is valid once an ID is allocated", () => {
		const findings = deriveAutoFindings(
			[overflowGroup],
			[languageFlag("iPhone 13", "iphone-13")],
			runId,
		);
		assert.deepEqual(finalized(findings).problems, []);
		const candidate = findings[1];
		assert.deepEqual(
			validateFindingsFile(
				{ ...emptyFindingsFile("foundations"), candidates: [candidate] },
				new Set(),
			).problems,
			[],
		);
	});
});

describe("singleGroupOf", () => {
	test("paths of one group give that group", () => {
		assert.equal(
			singleGroupOf(["foundations/tokens/a", "foundations/material/b"]),
			"foundations",
		);
	});

	test("paths of two groups give null", () => {
		assert.equal(
			singleGroupOf(["foundations/tokens/a", "components/lists/b"]),
			null,
		);
	});

	test("no paths give null", () => {
		assert.equal(singleGroupOf([]), null);
	});
});
