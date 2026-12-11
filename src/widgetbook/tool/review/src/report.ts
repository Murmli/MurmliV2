import { languages, themes } from "./devices.ts";
import type { UseCase } from "./enumeration.ts";
import type {
	Category,
	Evidence,
	Finding,
	FindingsFile,
	Severity,
} from "./findings.ts";
import { capturePath, escapeHtml } from "./html.ts";
import type { KnownDecision } from "./known-decisions.ts";
import type { Manifest } from "./manifest.ts";
import type { CaptureTarget } from "./route.ts";
import { describeStandard, type Standard } from "./standard.ts";

export type ReportData = {
	runFolderName: string;
	manifest: Manifest;
	useCases: UseCase[];
	captures: {
		target: CaptureTarget;
		file: string;
		unstable: boolean;
		flags: string[];
	}[];
	autoFindings: Finding[];
	findingsContext?: {
		file: FindingsFile;
		knownDecisions: KnownDecision[];
		standard: Standard;
	};
};

type FindingsContext = NonNullable<ReportData["findingsContext"]>;

const severityOrder: readonly Severity[] = ["blocker", "should", "polish"];

const severityLabels: Record<Severity, string> = {
	blocker: "Blocker",
	should: "Sollte",
	polish: "Feinschliff",
};

const categoryLabels: Record<Category, string> = {
	technical: "Technischer Fehler",
	"design-basis": "Design-Basis",
	"material-3": "Material 3",
	consistency: "Konsistenz",
	"use-case-quality": "Use-Case-Qualität",
};

const themeLabels: Record<string, string> = { Light: "Hell", Dark: "Dunkel" };

const canaryLabels = {
	overflow: "Overflow",
	exception: "Ausnahme",
	async: "Async",
} as const;

const styles = `
body { font-family: system-ui, sans-serif; margin: 1.5rem; color: #1b1b1f; background: #fff; }
h1, h2, h3 { margin: 1.2rem 0 0.4rem; }
dl { display: grid; grid-template-columns: max-content 1fr; gap: 0.2rem 1rem; }
dt { font-weight: 600; }
dd { margin: 0; white-space: pre-wrap; }
.badge { display: inline-block; padding: 0 0.5rem; border-radius: 0.7rem; background: #e3e3ea; font-size: 0.8rem; margin-right: 0.3rem; }
.badge.blocker { background: #ffd9d6; }
.badge.should { background: #ffe8b8; }
.badge.unstable { background: #d9e4ff; }
.badge.flag { background: #ead9ff; }
.provisional { font-weight: 600; color: #8a4b00; }
article.finding { border: 1px solid #c8c8d0; border-radius: 0.5rem; padding: 0.5rem 1rem; margin: 0.7rem 0; }
ul.evidence { list-style: none; display: flex; flex-wrap: wrap; gap: 0.6rem; padding: 0; }
ul.evidence li { font-size: 0.75rem; max-width: 130px; }
ul.evidence img { width: 120px; height: auto; border: 1px solid #c8c8d0; }
table.decisions { border-collapse: collapse; }
table.decisions th, table.decisions td { border: 1px solid #c8c8d0; padding: 0.3rem 0.5rem; text-align: left; vertical-align: top; }
table.sheet { border-collapse: collapse; margin: 0.4rem 0 1rem; }
table.sheet th, table.sheet td { border: 1px solid #c8c8d0; padding: 0.3rem; vertical-align: top; }
table.sheet img { width: 220px; height: auto; display: block; }
table.sheet figcaption { font-size: 0.75rem; }
figure { margin: 0; }
`;

export function renderReport(data: ReportData): string {
	const context = data.findingsContext;
	const body = [
		renderHeader(data),
		context === undefined
			? renderUnnumbered(data)
			: renderFindingSections(data, context),
		renderContactSheets(data),
	].join("\n");
	return `<!doctype html>
<html lang="de">
<head>
<meta charset="utf-8">
<title>${escapeHtml(`Durchsicht ${selectionName(data.manifest)}`)}</title>
<style>${styles}</style>
</head>
<body>
${body}
</body>
</html>
`;
}

function selectionName({ selection }: Manifest): string {
	if ("group" in selection) {
		return selection.group;
	}
	return "pathPrefix" in selection ? selection.pathPrefix : "alle Use Cases";
}

function renderHeader(data: ReportData): string {
	const { manifest } = data;
	const context = data.findingsContext;
	const candidateCount = context?.file.candidates.length ?? 0;
	const canary = Object.entries(manifest.canary.detected)
		.map(
			([name, detected]) =>
				`${canaryLabels[name as keyof typeof canaryLabels]} ${detected ? "ja" : "nein"}`,
		)
		.join(", ");
	const rows: [string, string][] = [
		["Lauf", data.runFolderName],
		[
			"Stand",
			`${manifest.git.sha}${manifest.git.dirty ? " mit lokalen Änderungen" : ""}`,
		],
		["Build-Modus", manifest.buildMode],
		[
			"Versionen",
			Object.entries(manifest.versions)
				.map(([name, version]) => `${name} ${version}`)
				.join(", "),
		],
		[
			"Geräte",
			manifest.devices
				.map(
					({ label, width, height, deviceScaleFactor }) =>
						`${label} (Fenster ${width}×${height}, DPR ${deviceScaleFactor})`,
				)
				.join("; "),
		],
		["Worker", String(manifest.workers)],
		[
			"Umfang",
			`${manifest.captured} von ${manifest.expected} Use Cases, ${manifest.capturedCaptures} von ${manifest.expectedCaptures} Aufnahmen`,
		],
		[
			"Gültigkeit",
			manifest.valid
				? "gültig"
				: `ungültig:\n${manifest.invalidReasons.join("\n")}`,
		],
		["Canary erkannt", canary],
		["Instabile Aufnahmen", String(manifest.unstable.length)],
		[
			"Fehler",
			`${manifest.errors.groups} Gruppen, ${manifest.errors.occurrences} Vorkommen`,
		],
		[
			"Flags",
			Object.entries(manifest.flags)
				.map(([kind, count]) => `${kind} ${count}`)
				.join(", "),
		],
	];
	const provisional =
		candidateCount === 0
			? ""
			: `<p class="provisional">${escapeHtml(
					candidateCount === 1
						? "vorläufig: 1 automatischer Befund noch nicht gegen die bekannten Entscheidungen geprüft"
						: `vorläufig: ${candidateCount} automatische Befunde noch nicht gegen die bekannten Entscheidungen geprüft`,
				)}</p>`;
	return `<header>
<h1>${escapeHtml(`Durchsicht ${selectionName(manifest)}`)}</h1>
<dl>
${rows.map(([label, value]) => `<dt>${escapeHtml(label)}</dt><dd>${escapeHtml(value)}</dd>`).join("\n")}
</dl>
<p>${escapeHtml(context === undefined ? "Maßstab: nicht angegeben" : describeStandard(context.standard))}</p>
${provisional}
</header>`;
}

function renderUnnumbered(data: ReportData): string {
	return `<section id="automatic-findings">
<h2>Automatische Befunde (${data.autoFindings.length}, noch ohne ID)</h2>
<p>${escapeHtml("Die Befunde sind noch nicht nummeriert und nicht gegen die bekannten Entscheidungen geprüft. npm run report -- --run <Lauf> --findings <Datei> --known-decisions <Datei> --board-excerpt <Datei> nummeriert sie.")}</p>
${data.autoFindings.map((finding) => renderFinding(finding, data.runFolderName)).join("\n")}
</section>`;
}

function renderFindingSections(
	data: ReportData,
	{ file, knownDecisions }: FindingsContext,
): string {
	const seen = file.findings.filter((finding) =>
		finding.evidence.some(({ run }) => run === data.runFolderName),
	);
	const notSeen = file.findings.filter((finding) => !seen.includes(finding));
	return [
		renderFindingList("findings", "Befunde", seen, data.runFolderName),
		file.candidates.length === 0
			? ""
			: `<section id="candidates">
<h2>Ungeprüfte automatische Befunde (${file.candidates.length})</h2>
<p>${escapeHtml("gegen KNOWN-DECISIONS.md prüfen: als Befund übernehmen, einer bekannten Entscheidung zuordnen oder verwerfen")}</p>
${file.candidates.map((candidate) => renderFinding(candidate, data.runFolderName)).join("\n")}
</section>`,
		renderKnownDecisions(file, knownDecisions),
		renderDismissals(file),
		notSeen.length === 0
			? ""
			: renderFindingList(
					"not-seen",
					"Nicht im aktuellen Lauf gesehen",
					notSeen,
					data.runFolderName,
				),
	]
		.filter((section) => section !== "")
		.join("\n");
}

function renderFindingList(
	id: string,
	title: string,
	findings: readonly Finding[],
	currentRun: string,
): string {
	const sorted = findings.toSorted(
		(left, right) =>
			severityOrder.indexOf(left.severity) -
				severityOrder.indexOf(right.severity) ||
			(left.id ?? "").localeCompare(right.id ?? "", undefined, {
				numeric: true,
			}),
	);
	return `<section id="${id}">
<h2>${escapeHtml(title)} (${sorted.length})</h2>
${sorted.length === 0 ? "<p>Keine.</p>" : sorted.map((finding) => renderFinding(finding, currentRun)).join("\n")}
</section>`;
}

function renderFinding(finding: Finding, currentRun: string): string {
	const fingerprint =
		finding.fingerprint === undefined
			? ""
			: `<p>Fingerprint: <code>${escapeHtml(finding.fingerprint)}</code></p>`;
	return `<article class="finding">
<h3>${escapeHtml(finding.id ?? "ohne ID")} <span class="badge ${finding.severity}">${escapeHtml(severityLabels[finding.severity])}</span><span class="badge">${escapeHtml(categoryLabels[finding.category])}</span> ${escapeHtml(finding.title)}</h3>
<p>Maßstab: ${escapeHtml(finding.standard.source)}, ${escapeHtml(finding.standard.reference)}</p>
<p>Empfehlung: ${escapeHtml(finding.recommendation)}</p>
${fingerprint}
<ul class="evidence">
${finding.evidence.map((entry) => renderEvidence(entry, currentRun)).join("\n")}
</ul>
</article>`;
}

function renderEvidence(entry: Evidence, currentRun: string): string {
	const label = `${entry.device} · ${themeLabel(entry.theme)} · ${entry.language}`;
	const path = capturePath(currentRun, entry.run, entry.screenshot);
	if (path === undefined) {
		return `<li>${escapeHtml(label)}<br>${escapeHtml(entry.useCase)}<br>${escapeHtml(entry.screenshot)}</li>`;
	}
	return `<li><a href="${escapeHtml(path)}"><img loading="lazy" src="${escapeHtml(path)}" alt="${escapeHtml(label)}"></a><br>${escapeHtml(label)}<br>${escapeHtml(entry.useCase)}</li>`;
}

function renderKnownDecisions(
	file: FindingsFile,
	knownDecisions: readonly KnownDecision[],
): string {
	const rows = file.knownDecisionMatches.map((match) => {
		const decision = knownDecisions.find(
			({ id }) => id === match.knownDecision,
		);
		return [
			match.knownDecision,
			decision?.decision ?? "",
			decision?.source ?? "",
			decision?.scope ?? "",
			match.useCases.join("\n"),
			match.note,
		];
	});
	return renderTable(
		"known-decisions",
		"Angewendete bekannte Entscheidungen",
		["KD", "Entscheidung", "Quelle", "Geltungsbereich", "Use Cases", "Notiz"],
		rows,
	);
}

function renderDismissals(file: FindingsFile): string {
	return renderTable(
		"dismissals",
		"Verworfene automatische Befunde",
		["Fingerprint", "Grund"],
		file.dismissals.map(({ fingerprint, reason }) => [fingerprint, reason]),
	);
}

function renderTable(
	id: string,
	title: string,
	headings: readonly string[],
	rows: readonly (readonly string[])[],
): string {
	if (rows.length === 0) {
		return "";
	}
	return `<section id="${id}">
<h2>${escapeHtml(title)} (${rows.length})</h2>
<table class="decisions">
<tr>${headings.map((heading) => `<th>${escapeHtml(heading)}</th>`).join("")}</tr>
${rows.map((row) => `<tr>${row.map((cell) => `<td>${escapeHtml(cell)}</td>`).join("")}</tr>`).join("\n")}
</table>
</section>`;
}

function renderContactSheets(data: ReportData): string {
	return `<section id="contact-sheets">
<h2>Kontaktbögen</h2>
${data.useCases.map((useCase) => renderUseCase(data, useCase)).join("\n")}
</section>`;
}

function renderUseCase(data: ReportData, useCase: UseCase): string {
	const captures = data.captures.filter(
		({ target }) => target.path === useCase.path,
	);
	const kinds = [...new Set(captures.flatMap(({ flags }) => flags))];
	const devices = [
		...new Set(captures.map(({ target }) => target.device.label)),
	];
	return `<section id="${escapeHtml(`use-case-${useCase.path.replace(/[^A-Za-z0-9_-]/g, "-")}`)}">
<h3>${escapeHtml(useCase.path)} (${escapeHtml(useCase.name)})</h3>
<p>Auffälligkeiten: ${escapeHtml(kinds.length === 0 ? "keine" : kinds.join(", "))}</p>
${devices.map((device) => renderSheet(data, captures, device)).join("\n")}
</section>`;
}

function renderSheet(
	data: ReportData,
	captures: ReportData["captures"],
	device: string,
): string {
	const rows = themes.map((theme) => {
		const cells = languages.map((language) => {
			const capture = captures.find(
				({ target }) =>
					target.device.label === device &&
					target.theme === theme &&
					target.language === language,
			);
			return `<td>${capture === undefined ? "fehlt" : renderCapture(data, capture, device)}</td>`;
		});
		return `<tr><th>${escapeHtml(themeLabel(theme))}</th>${cells.join("")}</tr>`;
	});
	return `<table class="sheet">
<caption>${escapeHtml(device)}</caption>
<tr><th></th>${languages.map((language) => `<th>${escapeHtml(language)}</th>`).join("")}</tr>
${rows.join("\n")}
</table>`;
}

function renderCapture(
	data: ReportData,
	capture: ReportData["captures"][number],
	device: string,
): string {
	const { target } = capture;
	const label = `${device} · ${themeLabel(target.theme)} · ${target.language}`;
	const path = capturePath(
		data.runFolderName,
		data.runFolderName,
		capture.file,
	);
	const badges = [
		capture.unstable ? '<span class="badge unstable">instabil</span>' : "",
		...capture.flags.map(
			(kind) => `<span class="badge flag">${escapeHtml(kind)}</span>`,
		),
	].join("");
	const image =
		path === undefined
			? escapeHtml(capture.file)
			: `<a href="${escapeHtml(path)}"><img loading="lazy" src="${escapeHtml(path)}" alt="${escapeHtml(label)}"></a>`;
	return `<figure>${image}<figcaption>${escapeHtml(label)} ${badges}</figcaption></figure>`;
}

function themeLabel(theme: string): string {
	return themeLabels[theme] ?? theme;
}
