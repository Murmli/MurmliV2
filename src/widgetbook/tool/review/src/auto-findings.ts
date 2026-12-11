import { languages, themes } from "./devices.ts";
import type { ErrorGroup, ErrorKind } from "./errors.ts";
import type { Evidence, Finding } from "./findings.ts";
import { type Flag, type FlagKind, flagKinds } from "./flags.ts";
import { type GroupName, groupOf } from "./groups.ts";

const toolSource = "Werkzeug";

const errorKindLabels: Record<ErrorKind, string> = {
	overflow: "Überlauf",
	exception: "Ausnahme",
	"page-error": "Seitenfehler",
	"request-failed": "Fehlgeschlagene Anfrage",
};

const flagTitles: Record<FlagKind, string> = {
	empty: "Fast leere Darstellung",
	monochrome: "Einfarbige Darstellung",
	edge: "Inhalt am Rand abgeschnitten",
	"identical-theme": "Hell und Dunkel sehen gleich aus",
	"identical-language": "Deutsch und Englisch sehen gleich aus",
};

const flagRecommendations: Record<FlagKind, string> = {
	empty: "Prüfen, ob der Use Case sichtbaren Inhalt zeigt",
	monochrome: "Prüfen, ob der Use Case sichtbaren Inhalt zeigt",
	edge: "Prüfen, ob Inhalt am Rand abgeschnitten wird",
	"identical-theme": "Prüfen, ob der Use Case das Theme sichtbar macht",
	"identical-language":
		"Prüfen, ob der Use Case Texte zeigt; sprachneutrale Use Cases als verworfen vermerken",
};

export function deriveAutoFindings(
	errorGroups: readonly ErrorGroup[],
	flags: readonly Flag[],
	runId: string,
): Finding[] {
	return [
		...errorGroups.map((group) => errorFinding(group, runId)),
		...flagFindings(flags, runId),
	];
}

export function singleGroupOf(paths: readonly string[]): GroupName | null {
	const names = new Set(paths.map(groupOf));
	const [name] = names;
	return names.size === 1 && name !== undefined ? name : null;
}

function errorFinding(group: ErrorGroup, runId: string): Finding {
	const cause =
		group.source ??
		`Bericht in errors.json, Use Case ${group.occurrences[0].useCase}`;
	return {
		origin: "auto",
		fingerprint: group.fingerprint,
		category: "technical",
		severity: "blocker",
		title: `${errorKindLabels[group.kind]}: ${group.summary}`,
		standard: {
			source: toolSource,
			reference:
				"Fehlerfreier Debug-Build (Konsole, Ausnahmen, Overflows, Anfragen)",
		},
		evidence: group.occurrences.map(
			({ useCase, device, theme, language, capture }) => ({
				useCase,
				device,
				theme,
				language,
				screenshot: capture,
				run: runId,
			}),
		),
		recommendation: `Ursache laut Fehlerbericht beheben (${cause})`,
	};
}

function flagFindings(flags: readonly Flag[], runId: string): Finding[] {
	return flagKinds.flatMap((kind) => {
		const byUseCase = new Map<string, Flag[]>();
		for (const flag of flags.filter((candidate) => candidate.kind === kind)) {
			byUseCase.set(flag.useCase, [
				...(byUseCase.get(flag.useCase) ?? []),
				flag,
			]);
		}
		return [...byUseCase]
			.toSorted(([left], [right]) => left.localeCompare(right))
			.map(([useCase, members]) => flagFinding(kind, useCase, members, runId));
	});
}

function flagFinding(
	kind: FlagKind,
	useCase: string,
	members: readonly Flag[],
	runId: string,
): Finding {
	return {
		origin: "auto",
		fingerprint: `flag|${kind}|${useCase}`,
		category: "use-case-quality",
		severity: kind === "identical-language" ? "polish" : "should",
		title: `${flagTitles[kind]}: ${useCase}`,
		standard: {
			source: toolSource,
			reference: `Auffälligkeits-Flag ${kind}, Schwellen in flags.json`,
		},
		evidence: members.flatMap((flag) => flagEvidence(flag, runId)),
		recommendation: flagRecommendations[kind],
	};
}

function flagEvidence(flag: Flag, runId: string): Evidence[] {
	return flag.files.map((file, index) => ({
		useCase: flag.useCase,
		device: flag.device,
		theme: flag.theme ?? themes[index],
		language: flag.language ?? languages[index],
		screenshot: file,
		run: runId,
	}));
}
